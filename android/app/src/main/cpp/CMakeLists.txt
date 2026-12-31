cmake_minimum_required(VERSION 3.22.1)
project(ru41_headless LANGUAGES C)

add_library(ru41_headless SHARED ru41_jni.c)
target_link_libraries(ru41_headless log)
