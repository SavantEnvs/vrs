// Fuzzes what `vrs details` prints for a file: tags (incl. capture_time_epoch), stream info,
// record counters, and the json overview.
#include <sstream>

#include <vrs/RecordFileReader.h>
#include <vrs/utils/RecordFileInfo.h>

#include "../scratch_file.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  ScratchFile file(data, size);
  if (!file.ok) {
    return 0;
  }
  vrs::RecordFileReader reader;
  if (reader.openFile(file.path) != 0) {
    return 0;
  }
  std::ostringstream out;
  vrs::RecordFileInfo::printOverview(out, reader, vrs::RecordFileInfo::Details::Everything);
  (void)vrs::RecordFileInfo::jsonOverview(reader, vrs::RecordFileInfo::Details::Everything);
  reader.closeFile();
  return 0;
}
