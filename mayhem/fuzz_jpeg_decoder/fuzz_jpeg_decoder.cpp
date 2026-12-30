// Fuzzes VRS's JPEG image block decoder (libjpeg-turbo) on raw bytes, as reached from the image
// content blocks of a record. (The PNG decoder crashes on empty input: known-findings/fuzz_png_decoder.)
#include <algorithm>
#include <cstdint>
#include <memory>
#include <vector>

#include <vrs/utils/PixelFrame.h>

namespace {
// Precondition from the library: PixelFrame::init (vrs/utils/PixelFrame.cpp:127) resizes its buffer
// to width * height * components, with the dimensions taken from the JPEG's SOF header and no cap
// (libjpeg only bounds each dimension to JPEG_MAX_DIMENSION = 65500). A ~600-byte file can thus ask
// for several GB; that is a decompression bomb, which a fuzzer's 2 GB rss limit reports as an OOM.
// Inputs declaring more than kMaxPixelBytes of output are rejected (-1), not patched.
constexpr uint64_t kMaxPixelBytes = 256u << 20;

// @return the declared w * h * components of the first SOF marker, or 0 if none is found.
uint64_t declaredPixelBytes(const uint8_t* d, size_t n) {
  size_t i = 2; // after SOI
  while (i + 4 <= n) {
    if (d[i] != 0xFF) {
      ++i;
      continue;
    }
    uint8_t m = d[i + 1];
    if (m == 0xFF) {
      ++i;
      continue;
    }
    if (m == 0x00 || m == 0x01 || (m >= 0xD0 && m <= 0xD8)) {
      i += 2;
      continue;
    }
    size_t len = (size_t{d[i + 2]} << 8) | d[i + 3];
    bool sof = (m >= 0xC0 && m <= 0xCF) && m != 0xC4 && m != 0xC8 && m != 0xCC;
    if (sof) {
      if (i + 10 > n) {
        return 0;
      }
      uint64_t h = (uint64_t{d[i + 5]} << 8) | d[i + 6];
      uint64_t w = (uint64_t{d[i + 7]} << 8) | d[i + 8];
      return w * h * std::max<uint64_t>(d[i + 9], 1) * 2; // x2: 16-bit output headroom
    }
    i += 2 + std::max<size_t>(len, 2);
  }
  return 0;
}
} // namespace

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (declaredPixelBytes(data, size) > kMaxPixelBytes) {
    return -1;
  }
  std::vector<uint8_t> buffer(data, data + size);
  vrs::utils::PixelFrame frame;
  if (frame.readJpegFrame(buffer)) {
    std::shared_ptr<vrs::utils::PixelFrame> normalized;
    frame.normalizeFrame(normalized, false);
  }
  return 0;
}
