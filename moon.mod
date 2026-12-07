// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "WangYF0829/moonxlsx"

version = "0.1.0"

readme = "README.mbt.md"

repository = "https://github.com/WangYF0829/moonxlsx"

license = "Apache-2.0"

keywords = [ "xlsx", "excel", "spreadsheet", "ooxml", "office" ]

// 库本身是纯计算，wasm / native / js 都能跑。
// 设为 native 是因为示例程序用 C FFI 写文件，只有 native 后端支持。
// 库的使用者可以在自己的 moon.mod 里覆盖这个设置。

preferred_target = "wasm"

description = "Pure MoonBit XLSX (OOXML SpreadsheetML) writer. Zero dependencies, no compression, no shared-strings table."
