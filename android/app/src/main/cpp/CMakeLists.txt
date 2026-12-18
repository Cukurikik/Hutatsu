cmake_minimum_required(VERSION 3.22.1)
project(hutatsu_discord LANGUAGES CXX)
# NO_DISCORD=ON (CI nightly without the proprietary SDK): no JNI lib. The
# Kotlin no-op stub never calls loadLibrary, so nothing references it.
if(NOT NO_DISCORD)
  # QUIET, not REQUIRED: the universal APK also builds x86_64, and the
  # proprietary SDK prefab may not ship every ABI. A missing ABI must
  # degrade to "Discord unavailable" on that ABI (the Kotlin bridge
  # already catches LinkageError from loadLibrary), never fail the
  # whole universal build.
  find_package(discord_partner_sdk QUIET CONFIG)
  if(TARGET discord_partner_sdk::discord_partner_sdk)
    add_library(hutatsu_discord SHARED discord_presence.cpp)
    target_compile_features(hutatsu_discord PRIVATE cxx_std_17)
    target_link_libraries(hutatsu_discord discord_partner_sdk::discord_partner_sdk log)
  else()
    message(WARNING "discord_partner_sdk prefab not found for this ABI; Discord presence unavailable on it")
  endif()
endif()
