// Fuzzes FileSpec parsing of a path / json / URI string (rapidjson, URI query decoding, chunk lists).
#include <string>

#include <vrs/FileSpec.h>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  std::string input(reinterpret_cast<const char*>(data), size);
  vrs::FileSpec spec;
  if (spec.fromPathJsonUri(input) != 0) {
    return 0;
  }
  std::string uri = spec.toPathJsonUri();
  (void)spec.toJson();
  vrs::FileSpec again;
  again.fromPathJsonUri(uri);
  again.fromPathJsonUri(spec.toJson());
  return 0;
}
