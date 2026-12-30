// Fuzzes DataLayout json parsing and layout mapping, plus ContentBlock format-string parsing.
// Input: three newline separated parts: layout json A, layout json B, content block format string.
#include <string>

#include <vrs/DataLayout.h>
#include <vrs/RecordFormat.h>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  std::string input(reinterpret_cast<const char*>(data), size);
  size_t p1 = input.find('\n');
  std::string a = input.substr(0, p1);
  std::string rest = p1 == std::string::npos ? std::string() : input.substr(p1 + 1);
  size_t p2 = rest.find('\n');
  std::string b = rest.substr(0, p2);
  std::string c = p2 == std::string::npos ? std::string() : rest.substr(p2 + 1);

  auto layoutA = vrs::DataLayout::makeFromJson(a);
  auto layoutB = vrs::DataLayout::makeFromJson(b);
  if (layoutA) {
    (void)layoutA->asJson();
    layoutA->initDataPiecesToDefaultValue();
  }
  if (layoutA && layoutB) {
    layoutB->mapLayout(*layoutA);
  }
  vrs::ContentBlock block(c);
  (void)block.asString();
  return 0;
}
