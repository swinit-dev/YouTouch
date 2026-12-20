cmake_minimum_required(VERSION 3.16)
project(yt.swinit-dev NONE)

execute_process(
    COMMAND dpkg-architecture -qDEB_HOST_ARCH
    OUTPUT_VARIABLE CLICK_ARCH
    OUTPUT_STRIP_TRAILING_WHITESPACE
)

configure_file(manifest.json.in ${CMAKE_CURRENT_BINARY_DIR}/manifest.json @ONLY)

install(DIRECTORY qml src assets DESTINATION ${CMAKE_INSTALL_PREFIX} USE_SOURCE_PERMISSIONS)
install(FILES yt.swinit-dev.apparmor yt.swinit-dev.desktop yt.swinit-dev.content-hub.json yt.swinit-dev.url-dispatcher DESTINATION ${CMAKE_INSTALL_PREFIX})
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/manifest.json DESTINATION ${CMAKE_INSTALL_PREFIX})
install(FILES yt.swinit-dev.metainfo.xml DESTINATION ${CMAKE_INSTALL_PREFIX}/usr/share/metainfo)
