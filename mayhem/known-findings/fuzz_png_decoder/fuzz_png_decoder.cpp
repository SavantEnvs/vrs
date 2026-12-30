// KNOWN FINDING, not built: PixelFrame::readPngFrame(buffer) crashes on an empty (or <8 byte) buffer.
// vrs/utils/PixelFramePng.cpp:287 calls png_sig_cmp(src.buffer.data(), 0, 8) before checking the size,
// so the empty input libFuzzer always tries first segfaults in memcmp (null data pointer).
#include <vector>

#include <vrs/utils/PixelFrame.h>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  std::vector<uint8_t> buffer(data, data + size);
  vrs::utils::PixelFrame frame;
  if (frame.readPngFrame(buffer)) {
    std::shared_ptr<vrs::utils::PixelFrame> normalized;
    frame.normalizeFrame(normalized, false);
  }
  return 0;
}
