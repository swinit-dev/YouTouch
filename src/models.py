def video_item(video_id, title="", channel="", channel_id="", avatar="", duration="",
               thumbnail="", meta="", published=""):
    return {
        "videoId": video_id,
        "title": title,
        "channel": channel,
        "channelId": channel_id,
        "channelAvatar": avatar,
        "duration": duration,
        "thumbnail": thumbnail or "https://i.ytimg.com/vi/%s/mqdefault.jpg" % video_id,
        "meta": meta,
        "published": published,
    }


def channel_item(channel_id, name="", avatar="", meta=""):
    return {"channelId": channel_id, "name": name, "avatar": avatar, "meta": meta}
