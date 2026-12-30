#!/usr/bin/env bash
# Builds VRS twice: (1) sanitized + DWARF 3 for the fuzz harnesses, (2) the project's NORMAL build
# with its unit tests, for mayhem/test.sh. Dependencies are all system (apt) packages, so a re-run
# works offline. Build dirs live under build/, which upstream's .gitignore covers.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS
cd "$SRC"
# Ocean comes from the in-image cache (Dockerfile), so no network is needed.
OCEAN_SRC=$(echo /opt/toolchains/deps/ocean-*/src)
RAPIDJSON_DIR=$(echo /opt/toolchains/deps/rapidjson-*)
OFFLINE="-DEXTERNAL_DEPENDENCIES_DIR=$RAPIDJSON_DIR -DFETCHCONTENT_SOURCE_DIR_OCEAN=$OCEAN_SRC -DFETCHCONTENT_FULLY_DISCONNECTED=ON"

# 1) (build type None + -O1 -UNDEBUG: asserts stay live in the fuzzed code) Sanitized project build with SanCov (-fsanitize=fuzzer-no-link, else only the harness has edges) (library only; the fuzz harnesses are linked below)
cmake -S . -B build/fuzz -G Ninja -DCMAKE_BUILD_TYPE=None -DUNIT_TESTS=OFF -DBUILD_TOOLS=OFF \
  -DBUILD_SAMPLES=OFF -Wno-dev $OFFLINE \
  -DCMAKE_C_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -O1 -UNDEBUG -fsanitize=fuzzer-no-link" \
  -DCMAKE_CXX_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -O1 -UNDEBUG -fsanitize=fuzzer-no-link"
cmake --build build/fuzz -j"$MAYHEM_JOBS" --target vrslib vrs_utils

# 2) Harnesses: fuzzer binary + standalone reproducer
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o build/lsan_off.o
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o build/standalone_main.o
LIBS=$(find build/fuzz -name '*.a' | sort)
SYSLIBS="-llz4 -lzstd -lpng -ljpeg -lturbojpeg -lopus -lfmt -lxxhash -lpthread -lrt"
for t in fuzz_record_file_reader fuzz_record_file_info fuzz_jpeg_decoder fuzz_file_spec fuzz_data_layout; do
  $CXX -std=c++17 $SANITIZER_FLAGS $DEBUG_FLAGS -I"$SRC" -I"$SRC/vrs/oss" "mayhem/$t/$t.cpp" build/lsan_off.o \
    $LIB_FUZZING_ENGINE -Wl,--start-group $LIBS -Wl,--end-group $SYSLIBS -o "/mayhem/$t"
  $CXX -std=c++17 $SANITIZER_FLAGS $DEBUG_FLAGS -I"$SRC" -I"$SRC/vrs/oss" "mayhem/$t/$t.cpp" build/lsan_off.o \
    build/standalone_main.o -Wl,--start-group $LIBS -Wl,--end-group $SYSLIBS -o "/mayhem/$t-standalone"
done

# 3) The project's own tests and CLI with NORMAL flags (independent of the sanitized build)
cmake -S . -B build/tests -G Ninja -DCMAKE_BUILD_TYPE=Release -DUNIT_TESTS=ON -DBUILD_TOOLS=ON \
  -DBUILD_SAMPLES=OFF -Wno-dev $OFFLINE \
  -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS"
cmake --build build/tests -j"$MAYHEM_JOBS"
