///|
/// 白盒测试：验证包内私有函数的实现细节。
///
/// 与 `moonxlsx_test.mbt`（黑盒，只用公开 API）的分工：
/// - 黑盒测试保证公开契约不被破坏
/// - 白盒测试覆盖内部辅助函数的边界情况
///
/// 运行：`moon test`

///|
/// 数值格式化：整数应去掉小数点。
test "数值格式化 整数" {
  assert_eq(format_number(3.0), "3")
  assert_eq(format_number(0.0), "0")
  assert_eq(format_number(-5.0), "-5")
  assert_eq(format_number(100.0), "100")
  assert_eq(format_number(1234567890.0), "1234567890")
}

///|
/// 数值格式化：小数应保留。
test "数值格式化 小数" {
  assert_eq(format_number(3.14), "3.14")
  assert_eq(format_number(-3.14), "-3.14")
  assert_eq(format_number(0.5), "0.5")
}

///|
/// 数值格式化：非有限值应降级为 0，避免生成非法 XML。
test "数值格式化 非有限值" {
  assert_eq(format_number(0.0 / 0.0), "0")
  assert_eq(format_number(1.0 / 0.0), "0")
  assert_eq(format_number(-1.0 / 0.0), "0")
}

///|
/// 单元格 XML：四种类型各自的输出结构。
test "单元格 XML 四种类型" {
  // 文本用 inlineStr
  let t = cell_xml(Cell::text(0, "hi"), 1)
  assert_true(t.contains("t=\"inlineStr\""))
  assert_true(t.contains("<t xml:space=\"preserve\">hi</t>"))
  assert_true(t.contains("r=\"A1\""))

  // 数值无 t 属性
  let n = cell_xml(Cell::number(1, 42.0), 2)
  assert_eq(n, "<c r=\"B2\"><v>42</v></c>")

  // 布尔 t="b"，值是 0/1
  assert_eq(
    cell_xml(Cell::bool(2, true), 3),
    "<c r=\"C3\" t=\"b\"><v>1</v></c>",
  )
  assert_eq(
    cell_xml(Cell::bool(2, false), 3),
    "<c r=\"C3\" t=\"b\"><v>0</v></c>",
  )

  // 空单元格自闭合
  assert_eq(cell_xml(Cell::empty(3), 4), "<c r=\"D4\"/>")
}

///|
/// 单元格 XML 中的文本必须转义。
test "单元格 XML 转义" {
  let xml = cell_xml(Cell::text(0, "a<b&c"), 1)
  assert_true(xml.contains("a&lt;b&amp;c"))
  assert_false(xml.contains("a<b&c"))
}

///|
/// 工作表 XML 应包含所有行与单元格。
test "工作表 XML 结构" {
  let sheet = Sheet::new("S", [
    Row::from_values(1, [text("a"), text("b")]),
    Row::from_values(2, [number(1.0)]),
  ])
  let xml = sheet_xml(sheet)
  assert_true(xml.contains("<worksheet"))
  assert_true(xml.contains("<sheetData>"))
  assert_true(xml.contains("<row r=\"1\">"))
  assert_true(xml.contains("<row r=\"2\">"))
  assert_true(xml.contains("r=\"A1\""))
  assert_true(xml.contains("r=\"B1\""))
  assert_true(xml.contains("r=\"A2\""))
  assert_true(xml.contains("</sheetData>"))
  assert_true(xml.contains("</worksheet>"))
}

///|
/// 工作表名中的特殊字符必须转义，否则破坏 workbook.xml。
test "工作表名转义" {
  let wb = Workbook::single(Sheet::empty("a<b&c"))
  let xml = workbook_xml(wb)
  assert_true(xml.contains("name=\"a&lt;b&amp;c\""))
  assert_false(xml.contains("name=\"a<b&c\""))
}

///|
/// workbook.xml 应为每张表生成 sheet 条目与递增的 rId。
test "workbook XML 多个表" {
  let wb = Workbook::new([Sheet::empty("A"), Sheet::empty("B")])
  let xml = workbook_xml(wb)
  assert_true(xml.contains("name=\"A\" sheetId=\"1\" r:id=\"rId1\""))
  assert_true(xml.contains("name=\"B\" sheetId=\"2\" r:id=\"rId2\""))
}

///|
/// workbook.xml.rels 应把 rIdN 映射到 sheetN.xml。
test "workbook rels 映射" {
  let xml = workbook_rels_xml(2)
  assert_true(xml.contains("Id=\"rId1\""))
  assert_true(xml.contains("Target=\"worksheets/sheet1.xml\""))
  assert_true(xml.contains("Id=\"rId2\""))
  assert_true(xml.contains("Target=\"worksheets/sheet2.xml\""))
}

///|
/// [Content_Types].xml 应为每张表声明 Override。
test "Content_Types 声明工作表" {
  let xml = content_types_xml(3)
  assert_true(xml.contains("/xl/worksheets/sheet1.xml"))
  assert_true(xml.contains("/xl/worksheets/sheet2.xml"))
  assert_true(xml.contains("/xl/worksheets/sheet3.xml"))
  assert_true(xml.contains("Extension=\"rels\""))
  assert_true(xml.contains("/xl/workbook.xml"))
  // 只有 3 张表，不应出现 sheet4
  assert_false(xml.contains("sheet4.xml"))
}

///|
/// 根关系应指向 xl/workbook.xml。
test "根关系" {
  let xml = root_rels_xml()
  assert_true(xml.contains("Target=\"xl/workbook.xml\""))
  assert_true(xml.contains("officeDocument"))
}

///|
/// 所有 XML 部件都应以声明头开头。
test "XML 声明头" {
  let decl = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
  assert_true(content_types_xml(1).has_prefix(decl))
  assert_true(root_rels_xml().has_prefix(decl))
  assert_true(
    workbook_xml(Workbook::single(Sheet::empty("A"))).has_prefix(decl),
  )
  assert_true(workbook_rels_xml(1).has_prefix(decl))
  assert_true(sheet_xml(Sheet::empty("A")).has_prefix(decl))
}

///|
/// MS-DOS 时间应固定为 1980-01-01，保证输出可复现。
test "DOS 时间固定" {
  let (date, time) = dos_datetime()
  // 日期：(0 << 9) | (1 << 5) | 1 = 33；时间：0
  assert_eq(date, 33)
  assert_eq(time, 0)
}

///|
/// 空归档应只包含 22 字节的结束记录。
test "build_zip 空归档" {
  let z = build_zip([])
  assert_eq(z.length(), 22)
  assert_eq(z[0], b'P')
  assert_eq(z[1], b'K')
  assert_eq(z[2], b'\x05')
  assert_eq(z[3], b'\x06')
}

///|
/// 单条目归档的长度应精确等于各部分之和。
test "build_zip 单条目结构" {
  let z = build_zip([ZipEntry::new("a.txt", b"hello")])
  // 本地头签名 PK\x03\x04
  assert_eq(z[0], b'P')
  assert_eq(z[1], b'K')
  assert_eq(z[2], b'\x03')
  assert_eq(z[3], b'\x04')
  // 总长度 = 30+5(name) + 5(data) + 46+5(name) + 22 = 113
  assert_eq(z.length(), 113)
}

///|
/// 归档中条目数应记录在结束记录里。
test "build_zip 条目计数" {
  let z = build_zip([ZipEntry::new("a", b"1"), ZipEntry::new("b", b"2")])
  // 结束记录从末尾倒数 22 字节开始，偏移 8-9 是总条目数（小端）
  let eocd = z.length() - 22
  assert_eq(z[eocd + 8], b'\x02')
  assert_eq(z[eocd + 9], b'\x00')
}

///|
/// 小端序写入应符合预期。
test "小端序写入" {
  let buf = Buffer()
  write_u16(buf, 0x1234)
  write_u32(buf, 0x12345678)
  let b = buf.to_bytes()
  assert_eq(b[0], b'\x34')
  assert_eq(b[1], b'\x12')
  assert_eq(b[2], b'\x78')
  assert_eq(b[3], b'\x56')
  assert_eq(b[4], b'\x34')
  assert_eq(b[5], b'\x12')
}
