import mmap
import os
import struct

TS_PACKET = 188
SUPPORTED_TS_AUDIO = {0x0F: ".aac", 0x03: ".mp3", 0x04: ".mp3"}


class AudioError(Exception):
    pass


def _u32(data, position):
    return struct.unpack_from(">I", data, position)[0]


def _u64(data, position):
    return struct.unpack_from(">Q", data, position)[0]


def _boxes(data, start, end):
    position = start
    while position + 8 <= end:
        size = _u32(data, position)
        kind = bytes(data[position + 4:position + 8])
        header = 8
        if size == 1:
            size = _u64(data, position + 8)
            header = 16
        elif size == 0:
            size = end - position
        if size < header:
            return
        yield kind, position + header, min(position + size, end), position
        position += size


def _child(data, start, end, wanted):
    for kind, payload, stop, begin in _boxes(data, start, end):
        if kind == wanted:
            return payload, stop, begin
    return None


def _children(data, start, end, wanted):
    return [(payload, stop, begin) for kind, payload, stop, begin in _boxes(data, start, end) if kind == wanted]


def _audio_track(data, moov_payload, moov_end):
    for trak_payload, trak_end, _ in _children(data, moov_payload, moov_end, b"trak"):
        mdia = _child(data, trak_payload, trak_end, b"mdia")
        if not mdia:
            continue
        hdlr = _child(data, mdia[0], mdia[1], b"hdlr")
        if not hdlr or bytes(data[hdlr[0] + 8:hdlr[0] + 12]) != b"soun":
            continue
        tkhd = _child(data, trak_payload, trak_end, b"tkhd")
        mdhd = _child(data, mdia[0], mdia[1], b"mdhd")
        minf = _child(data, mdia[0], mdia[1], b"minf")
        if not (tkhd and mdhd and minf):
            continue
        stbl = _child(data, minf[0], minf[1], b"stbl")
        if not stbl:
            continue
        stsd = _child(data, stbl[0], stbl[1], b"stsd")
        if not stsd:
            continue
        track_id = _u32(data, tkhd[0] + (20 if data[tkhd[0]] == 1 else 12))
        timescale = _u32(data, mdhd[0] + (20 if data[mdhd[0]] == 1 else 12))
        return {
            "id": track_id,
            "timescale": timescale,
            "stsd": bytes(data[stsd[2]:stsd[1]]),
            "stbl": stbl,
        }
    raise AudioError("The file has no audio track")


def _progressive_samples(data, stbl_payload, stbl_end):
    stsz = _child(data, stbl_payload, stbl_end, b"stsz")
    stts = _child(data, stbl_payload, stbl_end, b"stts")
    stsc = _child(data, stbl_payload, stbl_end, b"stsc")
    stco = _child(data, stbl_payload, stbl_end, b"stco")
    co64 = _child(data, stbl_payload, stbl_end, b"co64")
    if not (stsz and stts and stsc and (stco or co64)):
        raise AudioError("The audio track has no sample table")
    uniform = _u32(data, stsz[0] + 4)
    count = _u32(data, stsz[0] + 8)
    sizes = [uniform] * count if uniform else list(struct.unpack_from(">%dI" % count, data, stsz[0] + 12))
    durations = []
    entries = _u32(data, stts[0] + 4)
    for index in range(entries):
        number, delta = struct.unpack_from(">II", data, stts[0] + 8 + index * 8)
        durations.extend([delta] * number)
    chunk_box = co64 or stco
    chunk_count = _u32(data, chunk_box[0] + 4)
    if co64:
        offsets = list(struct.unpack_from(">%dQ" % chunk_count, data, chunk_box[0] + 8))
    else:
        offsets = list(struct.unpack_from(">%dI" % chunk_count, data, chunk_box[0] + 8))
    runs = []
    for index in range(_u32(data, stsc[0] + 4)):
        first, per_chunk, _ = struct.unpack_from(">III", data, stsc[0] + 8 + index * 12)
        runs.append((first, per_chunk))
    samples = []
    sample_index = 0
    for chunk_index in range(chunk_count):
        per_chunk = 0
        for first, value in runs:
            if first <= chunk_index + 1:
                per_chunk = value
        position = offsets[chunk_index]
        for _ in range(per_chunk):
            if sample_index >= count:
                break
            samples.append((position, sizes[sample_index], durations[sample_index] if sample_index < len(durations) else 0))
            position += sizes[sample_index]
            sample_index += 1
    return samples


def _fragmented_samples(data, moov_payload, moov_end, track_id, file_end):
    default_duration = 0
    default_size = 0
    mvex = _child(data, moov_payload, moov_end, b"mvex")
    if mvex:
        for payload, _, _ in _children(data, mvex[0], mvex[1], b"trex"):
            if _u32(data, payload + 4) == track_id:
                default_duration = _u32(data, payload + 12)
                default_size = _u32(data, payload + 16)
    samples = []
    for moof_payload, moof_end, moof_begin in _children(data, 0, file_end, b"moof"):
        for traf_payload, traf_end, _ in _children(data, moof_payload, moof_end, b"traf"):
            tfhd = _child(data, traf_payload, traf_end, b"tfhd")
            if not tfhd or _u32(data, tfhd[0] + 4) != track_id:
                continue
            flags = _u32(data, tfhd[0]) & 0xFFFFFF
            position = tfhd[0] + 8
            base = moof_begin
            if flags & 0x1:
                base = _u64(data, position)
                position += 8
            if flags & 0x2:
                position += 4
            duration = default_duration
            size = default_size
            if flags & 0x8:
                duration = _u32(data, position)
                position += 4
            if flags & 0x10:
                size = _u32(data, position)
            cursor = None
            for trun_payload, _, _ in _children(data, traf_payload, traf_end, b"trun"):
                trun_flags = _u32(data, trun_payload) & 0xFFFFFF
                count = _u32(data, trun_payload + 4)
                position = trun_payload + 8
                if trun_flags & 0x1:
                    cursor = base + struct.unpack_from(">i", data, position)[0]
                    position += 4
                elif cursor is None:
                    cursor = base
                if trun_flags & 0x4:
                    position += 4
                for _ in range(count):
                    sample_duration = duration
                    sample_size = size
                    if trun_flags & 0x100:
                        sample_duration = _u32(data, position)
                        position += 4
                    if trun_flags & 0x200:
                        sample_size = _u32(data, position)
                        position += 4
                    if trun_flags & 0x400:
                        position += 4
                    if trun_flags & 0x800:
                        position += 4
                    samples.append((cursor, sample_size, sample_duration))
                    cursor += sample_size
    return samples


def _box(kind, payload):
    return struct.pack(">I", len(payload) + 8) + kind + payload


def _full(kind, payload, version=0, flags=0):
    return _box(kind, struct.pack(">I", (version << 24) | flags) + payload)


def _build_moov(track, samples, chunk_offset):
    timescale = track["timescale"]
    total = sum(sample[2] for sample in samples)
    runs = []
    for _, _, delta in samples:
        if runs and runs[-1][1] == delta:
            runs[-1][0] += 1
        else:
            runs.append([1, delta])
    stts = _full(b"stts", struct.pack(">I", len(runs)) + b"".join(struct.pack(">II", n, d) for n, d in runs))
    stsc = _full(b"stsc", struct.pack(">IIII", 1, 1, len(samples), 1))
    stsz = _full(
        b"stsz",
        struct.pack(">II", 0, len(samples)) + struct.pack(">%dI" % len(samples), *[s[1] for s in samples]),
    )
    stco = _full(b"stco", struct.pack(">II", 1, chunk_offset))
    stbl = _box(b"stbl", track["stsd"] + stts + stsc + stsz + stco)
    url = _full(b"url ", b"", 0, 1)
    dinf = _box(b"dinf", _full(b"dref", struct.pack(">I", 1) + url))
    minf = _box(b"minf", _full(b"smhd", struct.pack(">HH", 0, 0)) + dinf + stbl)
    mdhd = _full(b"mdhd", struct.pack(">IIIIHH", 0, 0, timescale, total, 0x55C4, 0))
    hdlr = _full(b"hdlr", struct.pack(">I4s12s", 0, b"soun", b"") + b"SoundHandler\x00")
    mdia = _box(b"mdia", mdhd + hdlr + minf)
    matrix = struct.pack(">9I", 0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000)
    tkhd = _full(
        b"tkhd",
        struct.pack(">IIIII", 0, 0, 1, 0, total) + struct.pack(">8xhhhH", 0, 0, 0x0100, 0) + matrix + struct.pack(">II", 0, 0),
        0,
        7,
    )
    trak = _box(b"trak", tkhd + mdia)
    mvhd = _full(
        b"mvhd",
        struct.pack(">IIII", 0, 0, timescale, total)
        + struct.pack(">IH10x", 0x00010000, 0x0100)
        + matrix
        + b"\x00" * 24
        + struct.pack(">I", 2),
    )
    return _box(b"moov", mvhd + trak)


def _extract_mp4(data, output):
    file_end = len(data)
    moov = _child(data, 0, file_end, b"moov")
    if not moov:
        raise AudioError("The file has no movie header")
    track = _audio_track(data, moov[0], moov[1])
    if _children(data, 0, file_end, b"moof"):
        samples = _fragmented_samples(data, moov[0], moov[1], track["id"], file_end)
    else:
        samples = _progressive_samples(data, track["stbl"][0], track["stbl"][1])
    if not samples:
        raise AudioError("The audio track is empty")
    ftyp = _box(b"ftyp", b"M4A " + struct.pack(">I", 0) + b"M4A mp42isom")
    moov_size = len(_build_moov(track, samples, 0))
    payload_size = sum(sample[1] for sample in samples)
    chunk_offset = len(ftyp) + moov_size + 8
    if chunk_offset + payload_size >= 0xFFFFFFFF:
        raise AudioError("The audio is too large")
    temporary = output + ".part"
    with open(temporary, "wb") as handle:
        handle.write(ftyp)
        handle.write(_build_moov(track, samples, chunk_offset))
        handle.write(struct.pack(">I", payload_size + 8) + b"mdat")
        for position, size, _ in samples:
            handle.write(data[position:position + size])
    os.replace(temporary, output)


def _ts_payload(packet):
    control = (packet[3] >> 4) & 0x3
    if control in (0, 2):
        return b""
    start = 4
    if control == 3:
        start += 1 + packet[4]
    return packet[start:]


def _ts_section(packet):
    payload = _ts_payload(packet)
    if not payload or not (packet[1] & 0x40):
        return b""
    return payload[1 + payload[0]:]


def _find_ts_audio(data):
    total = len(data) // TS_PACKET
    pmt_pid = None
    for index in range(min(total, 5000)):
        packet = data[index * TS_PACKET:(index + 1) * TS_PACKET]
        if packet[0] != 0x47:
            raise AudioError("The transport stream is damaged")
        pid = ((packet[1] & 0x1F) << 8) | packet[2]
        if pid == 0 and pmt_pid is None:
            section = _ts_section(packet)
            if len(section) >= 12 and section[0] == 0:
                length = ((section[1] & 0x0F) << 8) | section[2]
                for entry in range(8, 3 + length - 4, 4):
                    program = (section[entry] << 8) | section[entry + 1]
                    if program:
                        pmt_pid = ((section[entry + 2] & 0x1F) << 8) | section[entry + 3]
                        break
        elif pmt_pid is not None and pid == pmt_pid:
            section = _ts_section(packet)
            if len(section) >= 12 and section[0] == 2:
                length = ((section[1] & 0x0F) << 8) | section[2]
                position = 12 + (((section[10] & 0x0F) << 8) | section[11])
                end = 3 + length - 4
                while position + 5 <= end:
                    stream_type = section[position]
                    stream_pid = ((section[position + 1] & 0x1F) << 8) | section[position + 2]
                    info = ((section[position + 3] & 0x0F) << 8) | section[position + 4]
                    if stream_type in SUPPORTED_TS_AUDIO:
                        return stream_pid, SUPPORTED_TS_AUDIO[stream_type]
                    position += 5 + info
                break
    raise AudioError("No supported audio stream was found")


def _extract_ts(data, output_base):
    pid_wanted, extension = _find_ts_audio(data)
    output = output_base + extension
    temporary = output + ".part"
    with open(temporary, "wb") as handle:
        for index in range(len(data) // TS_PACKET):
            packet = data[index * TS_PACKET:(index + 1) * TS_PACKET]
            if packet[0] != 0x47:
                continue
            if ((packet[1] & 0x1F) << 8 | packet[2]) != pid_wanted:
                continue
            payload = _ts_payload(packet)
            if packet[1] & 0x40:
                if len(payload) < 9 or payload[:3] != b"\x00\x00\x01":
                    continue
                payload = payload[9 + payload[8]:]
            handle.write(payload)
    os.replace(temporary, output)
    return output


def extract(source, output_base):
    with open(source, "rb") as handle:
        if os.path.getsize(source) < 16:
            raise AudioError("The downloaded file is empty")
        data = mmap.mmap(handle.fileno(), 0, access=mmap.ACCESS_READ)
        try:
            if data[0] == 0x47 and data[TS_PACKET] == 0x47:
                return _extract_ts(data, output_base)
            if bytes(data[4:8]) in (b"ftyp", b"styp", b"moov", b"moof", b"free", b"mdat"):
                output = output_base + ".m4a"
                _extract_mp4(data, output)
                return output
        finally:
            data.close()
    raise AudioError("Unsupported media container")
