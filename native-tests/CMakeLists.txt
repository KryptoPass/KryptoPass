cmake_minimum_required(VERSION 3.22)
project(kryptopass_native_tests LANGUAGES CXX)

find_package(Qt6 REQUIRED COMPONENTS Core DBus Qml QuickTest Test)
find_package(KF6Config CONFIG REQUIRED)
find_package(KF6I18n CONFIG REQUIRED)
set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

enable_testing()

add_executable(session_lock_tests
    session_lock_tests.cpp
    fakes/idle_time_fake.h
    ../src/native/session_lock.cpp
    ../src/native/session_lock.h
)
# Exercise event policy without a desktop poller or the user's live idle timers.
target_include_directories(session_lock_tests BEFORE PRIVATE fakes ../src)
target_link_libraries(session_lock_tests PRIVATE Qt6::Core Qt6::DBus Qt6::Test KF6::ConfigCore KF6::I18n)
if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(session_lock_tests PRIVATE -Wall -Wextra -Wpedantic -Werror)
endif()
add_test(NAME session_lock_tests COMMAND session_lock_tests)

# Runs ui/tests with KI18n set up; ui/tests/run_item_types.py drives it.
add_executable(qml_test_runner qml_test_runner.cpp)
target_link_libraries(qml_test_runner PRIVATE Qt6::Qml Qt6::QuickTest KF6::I18n KF6::I18nQml)
if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    target_compile_options(qml_test_runner PRIVATE -Wall -Wextra -Wpedantic -Werror)
endif()
