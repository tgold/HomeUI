cmake_minimum_required(VERSION 3.21)

project(HomeUI VERSION 0.1.0 LANGUAGES CXX)

include(GNUInstallDirs)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Qt6 6.4 QUIET COMPONENTS Network Quick QuickControls2)
if(NOT Qt6_FOUND)
    message(FATAL_ERROR
        "Qt 6.4 development files were not found.\n"
        "\n"
        "On Raspberry Pi OS / Debian / Ubuntu, install the required Qt packages first:\n"
        "  sudo apt update\n"
        "  sudo apt install g++ cmake qt6-base-dev qt6-declarative-dev \\\n"
        "    qml6-module-qtquick qml6-module-qtquick-controls \\\n"
        "    qml6-module-qtquick-templates qml6-module-qtquick-layouts \\\n"
        "    qml6-module-qtquick-window qml6-module-qtqml-workerscript\n"
        "\n"
        "Then re-run:\n"
        "  cmake -S . -B build-gcc -DCMAKE_CXX_COMPILER=g++\n"
        "\n"
        "If Qt was installed from the Qt online installer instead of apt, pass its prefix:\n"
        "  cmake -S . -B build-gcc -DCMAKE_CXX_COMPILER=g++ -DCMAKE_PREFIX_PATH=/path/to/Qt/6.x/gcc_arm64\n"
    )
endif()

option(HOMEUI_PHONE "Build the iPhone app or its desktop preview" OFF)
if(IOS)
    set(HOMEUI_PHONE ON)
endif()
if(EMSCRIPTEN)
    if(HOMEUI_PHONE)
        message(FATAL_ERROR "The web target uses the dashboard shell")
    endif()
    set(_entry src/web.cpp)
elseif(HOMEUI_PHONE)
    set(_entry src/phone.cpp)
else()
    set(_entry src/main.cpp src/ScreenIdleController.cpp src/ScreenIdleController.h)
    find_package(Qt6 6.4 QUIET COMPONENTS Mqtt)
endif()
set(HOMEUI_HAS_MQTT FALSE)
if(EMSCRIPTEN)
    message(STATUS "HomeUI web build (openHAB only)")
elseif(HOMEUI_PHONE)
    message(STATUS "HomeUI phone build (openHAB only)")
elseif(Qt6Mqtt_FOUND)
    set(HOMEUI_HAS_MQTT TRUE)
    message(STATUS "Qt6::Mqtt found - MQTT integration enabled")
else()
    message(WARNING
        "Qt6::Mqtt was not found - MQTT integration will be disabled.\n"
        "Debian / Raspberry Pi OS does not ship the Qt MQTT add-on in apt;\n"
        "run scripts/install-pi-deps.sh to build the matching qtmqtt release\n"
        "from source against the system Qt, or install qt6-mqtt-dev manually\n"
        "if a backport is available on your system."
    )
endif()

qt_standard_project_setup(REQUIRES 6.4)
if(EMSCRIPTEN)
    qt_policy(SET QTP0004 NEW)
endif()

# Skip qmlcachegen (QML -> C++ AOT). Required for arm64 Docker builds on x86_64
# hosts: g++ often segfaults under QEMU when compiling large generated QML files.
option(HOMEUI_NO_QML_CACHEGEN "Do not AOT-compile QML to C++ (use for QEMU/docker cross-builds)" OFF)

qt_add_executable(homeui
    src/DashboardConfig.cpp
    src/DashboardConfig.h
    src/MjpegView.cpp
    src/MjpegView.h
    src/InfluxHistoryClient.cpp
    src/InfluxHistoryClient.h
    src/OpenHabClient.cpp
    src/OpenHabClient.h
    src/SonosClient.cpp
    src/SonosClient.h
    ${_entry}
)

if(HOMEUI_PHONE)
    qt_add_resources(homeui "phone_config" PREFIX "/" FILES config/phone.json)
    set(_shell qml/Phone.qml)
else()
    set(_shell qml/Main.qml)
endif()

if(HOMEUI_HAS_MQTT)
    target_sources(homeui PRIVATE
        src/MqttClient.cpp
        src/MqttClient.h
    )
    target_compile_definitions(homeui PRIVATE HOMEUI_HAS_MQTT)
endif()

set(_homeui_qml_module_args
    URI HomeUI
    RESOURCE_PREFIX /
    VERSION 1.0
    QML_FILES
        ${_shell}
        qml/Theme.qml
        qml/components/ConfiguredPage.qml
        qml/components/LcarsChrome.qml
        qml/components/LcarsElbow.qml
        qml/components/PanelHeader.qml
        qml/components/ConfiguredPanel.qml
        qml/components/CameraTile.qml
        qml/components/ColorTile.qml
        qml/components/ControlsPanel.qml
        qml/components/ControlTile.qml
        qml/components/PowerButtons.qml
        qml/components/SwitchTile.qml
        qml/components/DimmerTile.qml
        qml/components/TunableWhiteTile.qml
        qml/components/DropdownTile.qml
        qml/components/EnergyPanel.qml
        qml/components/Format.js
        qml/components/EnergyCharts.qml
        qml/components/EnergySeries.js
        qml/components/GrafanaPanel.qml
        qml/components/HistorySparkline.qml
        qml/components/IrrigationFloorplanPanel.qml
        qml/components/MetricRow.qml
        qml/components/ModePanel.qml
        qml/components/MqttPanel.qml
        qml/components/PageTabs.qml
        qml/components/ProgressTile.qml
        qml/components/RoomPanel.qml
        qml/components/SceneTile.qml
        qml/components/SelectorTile.qml
        qml/components/ShutterTile.qml
        qml/components/SchematicPanel.qml
        qml/components/SonosPanel.qml
        qml/components/StatusBar.qml
        qml/components/ThermostatTile.qml
    RESOURCES
        assets/irrigation-floorplan.png
        assets/heat-pump-schematic.png
        assets/fonts/Antonio-Bold.ttf
        assets/fonts/Antonio-LCARS.ttf
)
if(HOMEUI_NO_QML_CACHEGEN)
    list(APPEND _homeui_qml_module_args NO_CACHEGEN)
endif()
set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(homeui ${_homeui_qml_module_args})

# Fixed resource path. The QML module prefix differs between Qt 6.4 and 6.5,
# and FontLoader was missing the file, so the panel kept the system font.
qt_add_resources(homeui "homeui_fonts"
    PREFIX "/homeui-fonts"
    BASE "${CMAKE_CURRENT_SOURCE_DIR}/assets/fonts"
    FILES
        assets/fonts/Antonio-LCARS.ttf
)

target_include_directories(homeui
    PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}/src
)

target_link_libraries(homeui
    PRIVATE
        Qt6::Quick
        Qt6::QuickControls2
        Qt6::Network
)

if(HOMEUI_HAS_MQTT)
    target_link_libraries(homeui PRIVATE Qt6::Mqtt)
endif()

set_target_properties(homeui PROPERTIES
    WIN32_EXECUTABLE TRUE
    MACOSX_BUNDLE TRUE
)

install(TARGETS homeui
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

if(IOS)
    set(HOMEUI_BUNDLE_ID "org.example.homeui" CACHE STRING "iOS signing identifier")
    set_target_properties(homeui PROPERTIES
        MACOSX_BUNDLE_GUI_IDENTIFIER "${HOMEUI_BUNDLE_ID}"
        MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/packaging/ios/Info.plist.in"
        XCODE_ATTRIBUTE_PRODUCT_BUNDLE_IDENTIFIER "${HOMEUI_BUNDLE_ID}"
        XCODE_ATTRIBUTE_TARGETED_DEVICE_FAMILY "1"
    )
endif()

if(HOMEUI_PHONE)
    return()
endif()
install(FILES config/dashboard.json
    DESTINATION ${CMAKE_INSTALL_SYSCONFDIR}/homeui
)

install(FILES assets/irrigation-floorplan.png
        assets/heat-pump-schematic.png
    DESTINATION ${CMAKE_INSTALL_DATADIR}/homeui/assets
)

install(FILES packaging/desktop/homeui.desktop
    DESTINATION ${CMAKE_INSTALL_DATADIR}/applications
)
