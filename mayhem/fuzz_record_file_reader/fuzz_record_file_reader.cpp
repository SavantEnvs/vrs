// Fuzzes VRS's file reader: file header, index, description & tags records, record headers,
// record decompression and content block parsing (RecordFormat / DataLayout / image / audio blocks).
#include <memory>
#include <vector>

#include <vrs/RecordFileReader.h>
#include <vrs/RecordFormatStreamPlayer.h>
#include <vrs/utils/PixelFrame.h>

#include "../scratch_file.h"

namespace {
using namespace vrs;

constexpr size_t kMaxFrameBytes = 256u << 20;

// Reads every content block the way a real player does: image blocks are decoded into a PixelFrame.
class AllBlocksPlayer : public RecordFormatStreamPlayer {
 public:
  bool onDataLayoutRead(const CurrentRecord&, size_t, DataLayout& dl) override {
    (void)dl.asJson();
    return true;
  }
  bool onImageRead(const CurrentRecord& record, size_t, const ContentBlock& cb) override {
    // Precondition from the library: PixelFrame(const ImageContentBlockSpec&) (PixelFrame.cpp:88)
    // resizes its buffer to spec.getRawImageSize(), computed from the width/height/stride fields of
    // the record format, with no cap. A tiny file can declare multi-GB frames (an OOM under the
    // fuzzer's rss limit, not a bug in the parser), so frames over kMaxFrameBytes are not decoded.
    const size_t rawSize = cb.image().getRawImageSize();
    if (rawSize != ContentBlock::kSizeUnknown && rawSize > kMaxFrameBytes) {
      return true;
    }
    std::shared_ptr<utils::PixelFrame> frame;
    if (utils::PixelFrame::readFrame(frame, record.reader, cb) && frame) {
      frame->decompressImage();
    }
    return true;
  }
  bool onAudioRead(const CurrentRecord& record, size_t, const ContentBlock& cb) override {
    size_t size = cb.getBlockSize();
    if (size != ContentBlock::kSizeUnknown && size <= (64u << 20)) {
      std::vector<uint8_t> buffer(size);
      record.reader->read(buffer);
    }
    return true;
  }
};
} // namespace

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  ScratchFile file(data, size);
  if (!file.ok) {
    return 0;
  }
  vrs::RecordFileReader reader;
  if (reader.openFile(file.path) != 0) {
    return 0;
  }
  (void)reader.getTags();
  std::vector<AllBlocksPlayer> players(reader.getStreams().size());
  size_t i = 0;
  for (auto id : reader.getStreams()) {
    (void)reader.getTags(id);
    reader.setStreamPlayer(id, &players[i++]);
  }
  reader.readAllRecords();
  reader.closeFile();
  return 0;
}
