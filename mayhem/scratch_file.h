// Shared helper: write the fuzz input to a unique temp file under $TMPDIR so VRS's path-based
// entry points (RecordFileReader::openFile, RecordFileInfo::printOverview) can read it.
#pragma once
#include <unistd.h>
#include <cstdint>
#include <cstdlib>
#include <string>

struct ScratchFile {
  std::string path;
  bool ok = false;
  ScratchFile(const uint8_t* data, size_t size) {
    const char* dir = getenv("TMPDIR");
    path = std::string(dir && *dir ? dir : "/tmp") + "/vrsfuzzXXXXXX";
    int fd = mkstemp(&path[0]);
    if (fd < 0) {
      return;
    }
    size_t done = 0;
    while (done < size) {
      ssize_t n = write(fd, data + done, size - done);
      if (n <= 0) {
        break;
      }
      done += static_cast<size_t>(n);
    }
    close(fd);
    ok = (done == size);
  }
  ~ScratchFile() {
    if (!path.empty()) {
      unlink(path.c_str());
    }
  }
};
