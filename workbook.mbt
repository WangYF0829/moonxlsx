///|
/// XLSX（OOXML SpreadsheetML）文档模型与序列化。
///
/// ## xlsx 文件结构
///
/// 一个最小的合法 xlsx 是包含以下部件的 ZIP 归档：
///
/// ```text
/// [Content_Types].xml              ← 声明各部件的 MIME 类型
/// _rels/.rels                      ← 包级关系：指向 xl/workbook.xml
/// xl/workbook.xml                  ← 工作簿：列出有哪些工作表
/// xl/_rels/workbook.xml.rels       ← 工作簿关系：指向各工作表
/// xl/worksheets/sheet1.xml         ← 工作表：实际的单元格数据
/// ```
///
/// 这五个部件缺一不可，否则 Excel 会报「文件已损坏」。

///|
/// 一张工作表。
#derive(Eq)
pub struct Sheet {
  /// 工作表名称，显示在 Excel 标签页上
  name : String
  /// 行数据
  rows : Array[Row]
}

///|
/// 创建一张工作表。
pub fn Sheet::new(name : String, rows : Array[Row]) -> Sheet {
  { name, rows, }
}

///|
/// 便捷构造：空工作表。
pub fn Sheet::empty(name : String) -> Sheet {
  { name, rows: [], }
}

///|
/// 一个工作簿：若干工作表。
#derive(Eq)
pub struct Workbook {
  /// 工作表列表，至少要有一张
  sheets : Array[Sheet]
}

///|
/// 创建工作簿。
pub fn Workbook::new(sheets : Array[Sheet]) -> Workbook {
  { sheets, }
}

///|
/// 便捷构造：只有一张工作表的工作簿。
pub fn Workbook::single(sheet : Sheet) -> Workbook {
  { sheets: [sheet], }
}

// ───────────────────────────── 数值格式化 ─────────────────────────────

///|
/// 把 Double 转成 XML 里的数值字面量。
///
/// OOXML 的 `<v>` 接受 `xsd:double` 词法形式，直接写 `to_string()` 的结果即可。
/// 但需要处理两种特殊情况：
///
/// 1. **整数不带小数点**：`3.0` 写成 `3` 更紧凑，也更符合 Excel 的习惯。
/// 2. **非有限值**：`NaN` / `Infinity` 不是合法的 `xsd:double`，
///    写入会导致文件损坏，这里降级成 `0`。
fn format_number(d : Double) -> String {
  if d.is_nan() || d.is_inf() {
    return "0"
  }
  if d == d.trunc() && d.abs() < 1.0e15 {
    // 是整数（且在安全范围内），去掉小数部分
    d.trunc().to_int64().to_string()
  } else {
    d.to_string()
  }
}

// ───────────────────────────── 各部件生成 ─────────────────────────────

///|
/// 生成 `[Content_Types].xml`。
///
/// 这个部件告诉 Excel：归档里有哪些类型的文件。
/// 每张工作表都要单独声明一个 Override 条目。
fn content_types_xml(sheet_count : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string(xml_declaration())
  sb.write_string(
    "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">",
  )
  sb.write_string(
    "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>",
  )
  sb.write_string(
    "<Default Extension=\"xml\" ContentType=\"application/xml\"/>",
  )
  sb.write_string(
    "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>",
  )
  for i = 1; i <= sheet_count; i = i + 1 {
    sb.write_string(
      "<Override PartName=\"/xl/worksheets/sheet" +
      i.to_string() +
      ".xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>",
    )
  }
  sb.write_string("</Types>")
  sb.to_string()
}

///|
/// 生成 `_rels/.rels`（包级关系）。
///
/// 固定内容：声明 workbook 是「办公室文档」类型的主部件。
fn root_rels_xml() -> String {
  xml_declaration() +
  "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" +
  "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/>" +
  "</Relationships>"
}

///|
/// 生成 `xl/workbook.xml`。
///
/// 工作表名必须做 XML 转义，否则名字里带 `<` 或 `&` 会破坏文件。
fn workbook_xml(wb : Workbook) -> String {
  let sb = StringBuilder()
  sb.write_string(xml_declaration())
  sb.write_string(
    "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">",
  )
  sb.write_string("<sheets>")
  for i = 0; i < wb.sheets.length(); i = i + 1 {
    // 关系 ID 从 rId1 开始，与 workbook.xml.rels 保持一致
    sb.write_string(
      "<sheet name=\"" +
      xml_escape(wb.sheets[i].name) +
      "\" sheetId=\"" +
      (i + 1).to_string() +
      "\" r:id=\"rId" +
      (i + 1).to_string() +
      "\"/>",
    )
  }
  sb.write_string("</sheets>")
  sb.write_string("</workbook>")
  sb.to_string()
}

///|
/// 生成 `xl/_rels/workbook.xml.rels`。
///
/// 把 `rIdN` 映射到具体的工作表文件 `worksheets/sheetN.xml`。
fn workbook_rels_xml(sheet_count : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string(xml_declaration())
  sb.write_string(
    "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">",
  )
  for i = 1; i <= sheet_count; i = i + 1 {
    sb.write_string(
      "<Relationship Id=\"rId" +
      i.to_string() +
      "\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet" +
      i.to_string() +
      ".xml\"/>",
    )
  }
  sb.write_string("</Relationships>")
  sb.to_string()
}

///|
/// 生成单个单元格 XML。
///
/// 按 `t` 属性分四种情况：
/// - `Text`   → `t="inlineStr"`，内容在 `<is><t>` 里
/// - `Number` → 无 `t` 属性（默认就是数字），内容在 `<v>` 里
/// - `Bool`   → `t="b"`，`<v>` 里是 `0` 或 `1`
/// - `Empty`  → 只输出 `<c>` 标签，无内容
fn cell_xml(cell : Cell, row_index : Int32) -> String {
  let r = cell_ref(cell.col, row_index)
  match cell.value {
    Text(s) =>
      "<c r=\"" +
      r +
      "\" t=\"inlineStr\"><is><t xml:space=\"preserve\">" +
      xml_escape(s) +
      "</t></is></c>"
    Number(d) => "<c r=\"" + r + "\"><v>" + format_number(d) + "</v></c>"
    Bool(b) =>
      "<c r=\"" +
      r +
      "\" t=\"b\"><v>" +
      (if b { "1" } else { "0" }) +
      "</v></c>"
    Empty => "<c r=\"" + r + "\"/>"
  }
}

///|
/// 生成一张工作表的 XML。
fn sheet_xml(sheet : Sheet) -> String {
  let sb = StringBuilder()
  sb.write_string(xml_declaration())
  sb.write_string(
    "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">",
  )
  sb.write_string("<sheetData>")
  for row in sheet.rows {
    sb.write_string("<row r=\"" + row.index.to_string() + "\">")
    for cell in row.cells {
      sb.write_string(cell_xml(cell, row.index))
    }
    sb.write_string("</row>")
  }
  sb.write_string("</sheetData>")
  sb.write_string("</worksheet>")
  sb.to_string()
}

///|
/// 把工作簿序列化成 xlsx 文件字节流。
///
/// ## 参数
/// - `wb`：工作簿，**至少要有一张工作表**
///
/// ## 返回
/// 完整的 xlsx 文件字节流，可直接写入磁盘或通过 HTTP 返回。
///
/// ## 示例
/// ```moonbit nocheck
/// let sheet = Sheet::new("成绩", [
///   Row::from_values(1, [Text("姓名"), Text("分数")]),
///   Row::from_values(2, [Text("张三"), Number(95.0)]),
/// ])
///
/// let bytes = to_xlsx(Workbook::single(sheet))
/// ```
///
/// ## 错误
/// 工作簿为空时 `abort`，因为 xlsx 规范要求至少一张工作表，
/// 生成零工作表的文件会让 Excel 报错。
///
/// ## 关于落盘
///
/// 本库只负责生成字节流，不提供文件写入 API —— MoonBit 核心库
/// （`moonbitlang/core`）不含文件系统操作，写文件需要引入外部包。
/// 保持零依赖能让本库在任何环境下都能构建和使用。
/// 调用方拿到 `Bytes` 后自行选择写入方式（示例程序用的是标准 I/O）。
pub fn to_xlsx(wb : Workbook) -> Bytes {
  if wb.sheets.length() == 0 {
    abort("Workbook must contain at least one sheet")
  }
  let n = wb.sheets.length()
  let entries : Array[ZipEntry] = []
  entries.push(
    ZipEntry::new("[Content_Types].xml", @utf8.encode(content_types_xml(n))),
  )
  entries.push(ZipEntry::new("_rels/.rels", @utf8.encode(root_rels_xml())))
  entries.push(ZipEntry::new("xl/workbook.xml", @utf8.encode(workbook_xml(wb))))
  entries.push(
    ZipEntry::new(
      "xl/_rels/workbook.xml.rels",
      @utf8.encode(workbook_rels_xml(n)),
    ),
  )
  for i = 0; i < n; i = i + 1 {
    entries.push(
      ZipEntry::new(
        "xl/worksheets/sheet" + (i + 1).to_string() + ".xml",
        @utf8.encode(sheet_xml(wb.sheets[i])),
      ),
    )
  }
  build_zip(entries)
}
