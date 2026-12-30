cmake_minimum_required(VERSION 3.24)
project(KryptoPassNativeDependencies LANGUAGES CXX)

option(KRYPTOPASS_SYSTEM_TRAY "Build the KDE StatusNotifierItem integration" ON)

find_package(KF6Contacts CONFIG REQUIRED)
find_package(KF6CoreAddons CONFIG REQUIRED)
find_package(KF6DBusAddons CONFIG REQUIRED)
find_package(KF6WidgetsAddons CONFIG REQUIRED)
find_package(KF6WindowSystem CONFIG REQUIRED)
find_package(KF6ConfigWidgets CONFIG REQUIRED)
find_package(KF6XmlGui CONFIG REQUIRED)
find_package(KF6Config CONFIG REQUIRED)
find_package(KF6I18n CONFIG REQUIRED)
find_package(KF6IconThemes CONFIG REQUIRED)
find_package(KF6IdleTime CONFIG REQUIRED)
find_package(KF6KIO CONFIG REQUIRED)
find_package(KPim6AkonadiContactWidgets CONFIG REQUIRED)

add_library(kryptopass_kde INTERFACE)
target_link_libraries(kryptopass_kde INTERFACE
    KF6::Contacts
    KF6::XmlGui
    KF6::ConfigCore
    KF6::ConfigGui
    KF6::ConfigWidgets
    KF6::CoreAddons
    KF6::DBusAddons
    KF6::I18n
    KF6::WidgetsAddons
    KF6::WindowSystem
    KF6::IconThemes
    KF6::IdleTime
    KF6::KIOGui
    KPim6::AkonadiCore
    KPim6::AkonadiContactCore
    KPim6::AkonadiContactWidgets
)

set(KRYPTOPASS_SYSTEM_TRAY_LIBRARY "")
if(KRYPTOPASS_SYSTEM_TRAY)
    find_package(KF6StatusNotifierItem CONFIG REQUIRED)
    target_link_libraries(kryptopass_kde INTERFACE KF6::StatusNotifierItem)
    set(KRYPTOPASS_SYSTEM_TRAY_LIBRARY "$<TARGET_LINKER_FILE:KF6::StatusNotifierItem>")
endif()

# Resolve the SDK's transitive includes rather than assuming a distro's layout.
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/includes.txt"
    CONTENT "$<JOIN:$<TARGET_PROPERTY:kryptopass_kde,INTERFACE_INCLUDE_DIRECTORIES>,\n>\n")
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/libraries.txt" CONTENT
    "$<TARGET_LINKER_FILE:KF6::Contacts>\n$<TARGET_LINKER_FILE:KF6::XmlGui>\n$<TARGET_LINKER_FILE:KF6::ConfigCore>\n$<TARGET_LINKER_FILE:KF6::ConfigGui>\n$<TARGET_LINKER_FILE:KF6::ConfigWidgets>\n$<TARGET_LINKER_FILE:KF6::CoreAddons>\n$<TARGET_LINKER_FILE:KF6::DBusAddons>\n$<TARGET_LINKER_FILE:KF6::I18n>\n$<TARGET_LINKER_FILE:KF6::WidgetsAddons>\n$<TARGET_LINKER_FILE:KF6::WindowSystem>\n$<TARGET_LINKER_FILE:KF6::IconThemes>\n$<TARGET_LINKER_FILE:KF6::IdleTime>\n$<TARGET_LINKER_FILE:KF6::KIOGui>\n$<TARGET_LINKER_FILE:KPim6::AkonadiCore>\n$<TARGET_LINKER_FILE:KPim6::AkonadiContactCore>\n$<TARGET_LINKER_FILE:KPim6::AkonadiContactWidgets>\n${KRYPTOPASS_SYSTEM_TRAY_LIBRARY}\n")
