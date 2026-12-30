# The eSpeak packer runs during compilation and links ggml-base. The server
# also runs --help on the builder. Only inference may require the target ISA.
if(AUDIO_CPU_ARCH)
    add_compile_options("$<$<COMPILE_LANGUAGE:C,CXX>:-mtune=${AUDIO_CPU_ARCH}>")
    # The top-level include runs before audio.cpp adds its bundled GGML.
    cmake_language(DEFER CALL target_compile_options ggml-cpu PRIVATE "-march=${AUDIO_CPU_ARCH}")
endif()
