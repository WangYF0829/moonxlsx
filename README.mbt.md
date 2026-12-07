# moonxlsx

纯 MoonBit 实现的 XLSX（OOXML SpreadsheetML）**写入**库。零依赖。

> 生态里已有若干「读 xlsx / 转 Markdown」的包（`markitdown`、`moonods`、`doc_parser`），
> 但**没有专门做写入的库**。本项目补的就是这一环：从零生成可被 Excel、
> LibreOffice、WPS、Python openpyxl 正常打开的 `.xlsx` 文件。

## 特性

- **零依赖** —— 只用 `moonbitlang/core`，不引入任何第三方包
- **四种单元格类型** —— 文本、数值、布尔、空值
- **多工作表** —— 一个工作簿可含任意张表
- **类型安全** —— 用 `CellValue` 枚举而非字符串拼接
- **输出确定** —— 相同输入产生逐字节相同的文件（便于测试与可复现构建）
- **XML 转义完备** —— `& < > " '` 全部处理，不会生成畸形 XML
- **跨后端** —— 纯计算，wasm / wasm-gc / js / native 都能跑

## 安装

```bash
moon add <your-name>/moonxlsx
```

在 `moon.pkg` 中导入：

```moonbit nocheck
///|
import {
  "<your-name>/moonxlsx" @lib,
}
```

## 快速开始

```moonbit nocheck
///|
fn main {
  let sheet = @lib.Sheet::new("成绩表", [
    @lib.Row::from_values(1, [
      @lib.text("姓名"),
      @lib.text("分数"),
      @lib.text("及格"),
    ]),
    @lib.Row::from_values(2, [
      @lib.text("张三"),
      @lib.number(95.0),
      @lib.bool(true),
    ]),
    @lib.Row::from_values(3, [
      @lib.text("李四"),
      @lib.number(58.5),
      @lib.bool(false),
    ]),
  ])
  let bytes = @lib.to_xlsx(@lib.Workbook::single(sheet))
  // bytes 就是完整的 .xlsx 文件内容
}
```

多工作表：

```moonbit nocheck
///|
let wb = @lib.Workbook::new([sheet1, sheet2, sheet3])

///|
let bytes = @lib.to_xlsx(wb)
```

## API 一览

### 单元格值

| 构造器 | 说明 | OOXML 表示 |
|---|---|---|
| `@lib.text(s)` | 文本 | `t="inlineStr"`，内容在 `<is><t>` |
| `@lib.number(d)` | 数值 | 无 `t` 属性，内容在 `<v>` |
| `@lib.bool(b)` | 布尔 | `t="b"`，`<v>` 为 `0` / `1` |
| `@lib.empty()` | 空单元格 | 自闭合 `<c/>` |

### 数据结构

- `Cell` —— `{ col : Int, value : CellValue }`
  - `Cell::text(col, s)` / `Cell::number(col, d)` / `Cell::bool(col, b)` / `Cell::empty(col)`
- `Row` —— `{ index : Int, cells : Array[Cell] }`
  - `Row::new(index, cells)` —— 显式指定列索引
  - `Row::from_values(index, values)` —— 列索引自动从 0 递增
- `Sheet` —— `{ name : String, rows : Array[Row] }`
  - `Sheet::new(name, rows)` / `Sheet::empty(name)`
- `Workbook` —— `{ sheets : Array[Sheet] }`
  - `Workbook::new(sheets)` / `Workbook::single(sheet)`

### 入口

- `to_xlsx(wb : Workbook) -> Bytes` —— 序列化成 xlsx 字节流
  - **工作簿必须至少有一张工作表**，否则 `abort`

### 工具函数

- `col_to_name(col : Int) -> String` —— 列索引转列名（`0 → "A"`，`26 → "AA"`）
- `cell_ref(col : Int, row : Int) -> String` —— 单元格引用（`(0, 1) → "A1"`）
- `xml_escape(s : String) -> String` —— XML 文本转义
- `crc32(data : Bytes) -> UInt` —— CRC-32（IEEE 802.3）
- `build_zip(entries : Array[ZipEntry]) -> Bytes` —— ZIP 归档（Store 模式）

## 关于落盘

本库**只生成字节流，不提供文件写入 API**。原因：

1. `moonbitlang/core` 不含文件系统操作，写文件必须引入外部依赖
2. C FFI（`fopen` / `fwrite`）只在 native 后端可用，在 wasm / js 后端会编译失败

保持零依赖换来的是**任何后端、任何环境都能构建**。落盘由调用方自行处理：

- **native 后端**：用 `extern "C" fn fopen(...)` 等 FFI
- **其他后端**：把 `Bytes` 交给宿主环境（JS 的 `fs`、Wasm 的 WASI）
- **验证 / 测试**：见下方「端到端验证」

## 端到端验证

单元测试只能证明「我们认为的 xlsx」是对的。让 **Python openpyxl 真的读出来**
才算证明文件符合 OOXML 规范：

```bash
moon run cmd/dump > dump.txt
pip install openpyxl
python scripts/verify.py dump.txt demo.xlsx
```

`scripts/verify.py` 会：
1. 从 hex dump 还原二进制
2. 用 `zipfile` 校验 ZIP 结构与 CRC
3. 检查 4 个必需部件是否齐全
4. 用 openpyxl 打开，逐个断言单元格值（文本 / 数值 / 布尔 / 空值 / 中文 / 转义 / 负数 / 大数）

CI 里有一个独立的 `e2e` job 跑这个流程。

## 设计说明

### 为什么用 `inlineStr` 而不是 `sharedStrings`

共享字符串表（`t="s"`）是 Excel 的默认做法，能压缩重复字符串，但要求额外维护
`xl/sharedStrings.xml` 并做索引映射。`inlineStr` 是规范明确支持的替代方案，
Excel / LibreOffice / openpyxl 都能正常读取，且**省掉一张表的维护**。
对生成场景（重复字符串不多）这是更简洁的选择。

### 为什么 ZIP 用 Store（不压缩）

xlsx 规范允许条目使用 Store 模式。Store 模式的 ZIP 结构只有
「本地文件头 + 数据 + 中央目录 + 结束记录」，逻辑清晰不易出错。
压缩只是体积优化，不影响功能；不压缩还避免了引入 deflate 实现的风险。

代价是文件体积偏大（约为压缩版的 3–5 倍）。如果需要压缩，
可以在 `build_zip` 里把压缩方法从 `0`（Store）改成 `8`（Deflate）
并接入 `moonbitlang/core/compress`。

### 为什么输出是确定性的

ZIP 条目需要记录修改时间。这里固定使用 MS-DOS 纪元（1980-01-01 00:00:00），
因此相同输入产生**逐字节相同**的输出。这对测试（可做字节级比对）
和可复现构建都有价值。

### 生成的 xlsx 结构

```text
[Content_Types].xml              ← 声明各部件 MIME 类型
_rels/.rels                      ← 包级关系 → xl/workbook.xml
xl/workbook.xml                  ← 工作簿：列出工作表
xl/_rels/workbook.xml.rels       ← 工作簿关系 → worksheets/sheetN.xml
xl/worksheets/sheet1.xml         ← 工作表数据
xl/worksheets/sheet2.xml
...
```

五个部件缺一不可，否则 Excel 会报「文件已损坏」。

## 边界（不做什么）

明确划清边界比堆功能更重要：

- ❌ **不读 xlsx** —— 生态里已有 `markitdown`、`moonods` 等
- ❌ **不编辑已有文件** —— 只做从零生成
- ❌ **不做样式**（字体、颜色、边框）—— 当前版本只写值
- ❌ **不做公式** —— 只写静态值
- ❌ **不做列宽 / 行高 / 合并单元格**
- ❌ **不做 docx / pptx** —— 后续可扩展

## 测试

```bash
moon test          # 43 个测试
moon check --deny-warn
moon fmt --check
```

- `moonxlsx_test.mbt` —— 黑盒测试，只用公开 API，验证契约
- `moonxlsx_wbtest.mbt` —— 白盒测试，覆盖私有函数的边界情况
- `scripts/verify.py` —— 端到端，openpyxl 真实读取

## 许可证

Apache-2.0

## 参考资料

- [ECMA-376 Part 1](https://ecma-international.org/publications-and-standards/standards/ecma-376/) —— OOXML 规范，§18.3 覆盖 SpreadsheetML
- [PKZIP APPNOTE](https://pkware.cachefly.net/webdocs/corpcom/appnote.txt) —— ZIP 格式规范
- [RFC 1952](https://www.rfc-editor.org/rfc/rfc1952) —— GZIP 格式（CRC-32 定义）
