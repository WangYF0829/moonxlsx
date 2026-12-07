///|
/// 黑盒测试：只通过公开 API 验证行为，不依赖内部实现细节。
///
/// 运行：`moon test`
///
/// 私有函数（`format_number`、`cell_xml` 等）的测试在
/// `moonxlsx_wbtest.mbt`（白盒测试）里。
///
/// ## 为什么处处写 `@moonxlsx.`
///
/// `moon check --deny-warn`（CI 用的严格模式）要求黑盒测试显式写包名，
/// 隐式导入会产生 `test_unqualified_package` 警告。

///|
/// 最小可用工作簿：一张表、一行、一个文本单元格。
test "最小工作簿" {
  let sheet = @moonxlsx.Sheet::new("Sheet1", [
    @moonxlsx.Row::from_values(1, [@moonxlsx.text("hello")]),
  ])
  let bytes = @moonxlsx.to_xlsx(@moonxlsx.Workbook::single(sheet))
  // 至少包含 5 个部件，每个部件有头部开销
  assert_true(bytes.length() > 200)
  // ZIP 本地文件头签名 PK\x03\x04
  assert_eq(bytes[0], b'P')
  assert_eq(bytes[1], b'K')
  assert_eq(bytes[2], b'\x03')
  assert_eq(bytes[3], b'\x04')
}

///|
/// 空工作表也应是合法文件。
test "空工作表" {
  let bytes = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(@moonxlsx.Sheet::empty("Empty")),
  )
  assert_true(bytes.length() > 0)
  assert_eq(bytes[0], b'P')
}

///|
/// 多工作表：条目数应随工作表数增加。
test "多工作表" {
  let one = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(@moonxlsx.Sheet::empty("A")),
  )
  let three = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::new([
      @moonxlsx.Sheet::empty("A"),
      @moonxlsx.Sheet::empty("B"),
      @moonxlsx.Sheet::empty("C"),
    ]),
  )
  // 每多一张表，多一个 sheetN.xml 条目（约 150+ 字节）
  assert_true(three.length() > one.length() + 200)
}

///|
/// 行数增加，文件应变大。
test "行数影响体积" {
  let small = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(
      @moonxlsx.Sheet::new("S", [
        @moonxlsx.Row::from_values(1, [@moonxlsx.text("a")]),
      ]),
    ),
  )
  let big_rows : Array[@moonxlsx.Row] = []
  for i = 1; i <= 50; i = i + 1 {
    big_rows.push(
      @moonxlsx.Row::from_values(i, [
        @moonxlsx.text("cell"),
        @moonxlsx.number(i.to_double()),
      ]),
    )
  }
  let big = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(@moonxlsx.Sheet::new("S", big_rows)),
  )
  assert_true(big.length() > small.length() + 1000)
}

///|
/// 单元格值构造器应产生正确的变体。
///
/// 黑盒测试无法直接构造只读枚举的变体（`Text(...)` 在包外不可用），
/// 所以用模式匹配验证构造结果。
test "单元格值构造器" {
  match @moonxlsx.text("a") {
    Text(s) => assert_eq(s, "a")
    _ => fail("text() 应产生 Text 变体")
  }
  match @moonxlsx.number(1.5) {
    Number(d) => assert_eq(d, 1.5)
    _ => fail("number() 应产生 Number 变体")
  }
  match @moonxlsx.bool(true) {
    Bool(b) => assert_true(b)
    _ => fail("bool() 应产生 Bool 变体")
  }
  match @moonxlsx.empty() {
    Empty => ()
    _ => fail("empty() 应产生 Empty 变体")
  }
}

///|
/// 单元格构造器应保留列索引。
test "单元格构造器保留列索引" {
  assert_eq(@moonxlsx.Cell::text(3, "x").col, 3)
  assert_eq(@moonxlsx.Cell::number(0, 1.0).col, 0)
  assert_eq(@moonxlsx.Cell::bool(7, false).col, 7)
  assert_eq(@moonxlsx.Cell::empty(2).col, 2)
}

///|
/// Row::from_values 应按顺序分配列索引。
test "Row::from_values 列索引递增" {
  let row = @moonxlsx.Row::from_values(1, [
    @moonxlsx.text("a"),
    @moonxlsx.text("b"),
    @moonxlsx.text("c"),
  ])
  assert_eq(row.index, 1)
  assert_eq(row.cells.length(), 3)
  assert_eq(row.cells[0].col, 0)
  assert_eq(row.cells[1].col, 1)
  assert_eq(row.cells[2].col, 2)
}

///|
/// 空行应产生零单元格。
test "空行" {
  let row = @moonxlsx.Row::from_values(1, [])
  assert_eq(row.cells.length(), 0)
}

///|
/// ZIP 应为每个条目记录正确的 CRC-32。
test "ZIP 记录 CRC32" {
  let data = b"hello"
  let z = @moonxlsx.build_zip([@moonxlsx.ZipEntry::new("a.txt", data)])
  let expected = @moonxlsx.crc32(data)
  // 本地头偏移 14-17 是 CRC-32（小端）
  let got = z[14].to_uint() |
    (z[15].to_uint() << 8) |
    (z[16].to_uint() << 16) |
    (z[17].to_uint() << 24)
  assert_eq(got, expected)
}

///|
/// 生成结果必须是确定性的：相同输入产生逐字节相同的输出。
/// 这对测试和可复现构建都很重要。
test "输出确定性" {
  let sheet = @moonxlsx.Sheet::new("S", [
    @moonxlsx.Row::from_values(1, [
      @moonxlsx.text("a"),
      @moonxlsx.number(1.0),
      @moonxlsx.bool(true),
    ]),
  ])
  let a = @moonxlsx.to_xlsx(@moonxlsx.Workbook::single(sheet))
  let b = @moonxlsx.to_xlsx(@moonxlsx.Workbook::single(sheet))
  assert_eq(a.length(), b.length())
  for i = 0; i < a.length(); i = i + 1 {
    assert_eq(a[i], b[i])
  }
}

///|
/// 中文内容应原样保留（UTF-8 编码）。
test "中文内容" {
  let bytes = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(
      @moonxlsx.Sheet::new("中文表", [
        @moonxlsx.Row::from_values(1, [@moonxlsx.text("中文字符")]),
      ]),
    ),
  )
  // 「中」的 UTF-8 是 E4 B8 AD，文件中应能找到这组字节
  let mut found = false
  for i = 0; i + 2 < bytes.length(); i = i + 1 {
    if bytes[i] == b'\xE4' && bytes[i + 1] == b'\xB8' && bytes[i + 2] == b'\xAD' {
      found = true
      break
    }
  }
  assert_true(found)
}

///|
/// 特殊字符经转义后应出现在文件中。
test "特殊字符转义" {
  let original = "a<b&c"
  let sheet = @moonxlsx.Sheet::new("S", [
    @moonxlsx.Row::from_values(1, [@moonxlsx.text(original)]),
  ])
  let bytes = @moonxlsx.to_xlsx(@moonxlsx.Workbook::single(sheet))
  // 转义后的形式应出现在文件中
  let escaped = @moonxlsx.xml_escape(original)
  let enc = @utf8.encode(escaped)
  let mut found = false
  for i = 0; i + enc.length() <= bytes.length(); i = i + 1 {
    let mut all = true
    for j = 0; j < enc.length(); j = j + 1 {
      if bytes[i + j] != enc[j] {
        all = false
        break
      }
    }
    if all {
      found = true
      break
    }
  }
  assert_true(found)
}

///|
/// 压力：1000 行不应崩溃，且体积合理。
test "压力：1000 行" {
  let rows : Array[@moonxlsx.Row] = []
  for i = 1; i <= 1000; i = i + 1 {
    rows.push(
      @moonxlsx.Row::from_values(i, [
        @moonxlsx.text("row" + i.to_string()),
        @moonxlsx.number(i.to_double()),
        @moonxlsx.bool(i % 2 == 0),
      ]),
    )
  }
  let bytes = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(@moonxlsx.Sheet::new("Big", rows)),
  )
  // 每行约 100 字节，1000 行应在 100KB 以上
  assert_true(bytes.length() > 100000)
}

///|
/// 单张工作表是 `to_xlsx` 的合法输入下限。
///
/// 空工作簿（零张表）会 `abort` —— xlsx 规范要求至少一张工作表，
/// 生成零工作表的文件会让 Excel 报「文件已损坏」。
/// `abort` 在 wasm 后端无法被 `try/catch` 捕获，所以这里只验证
/// 合法边界（1 张表）能正常工作，不去断言 panic 行为。
test "工作表数量下界" {
  let bytes = @moonxlsx.to_xlsx(
    @moonxlsx.Workbook::single(@moonxlsx.Sheet::empty("Only")),
  )
  assert_true(bytes.length() > 0)
  assert_eq(bytes[0], b'P')
}

///|
/// 列名转换的边界（含双字母与三字母列）。
test "列名转换边界" {
  assert_eq(@moonxlsx.col_to_name(0), "A")
  assert_eq(@moonxlsx.col_to_name(25), "Z")
  assert_eq(@moonxlsx.col_to_name(26), "AA")
  assert_eq(@moonxlsx.col_to_name(51), "AZ")
  assert_eq(@moonxlsx.col_to_name(52), "BA")
  assert_eq(@moonxlsx.col_to_name(701), "ZZ")
  assert_eq(@moonxlsx.col_to_name(702), "AAA")
}

///|
/// 单元格引用应与 Excel 一致。
test "单元格引用" {
  assert_eq(@moonxlsx.cell_ref(0, 1), "A1")
  assert_eq(@moonxlsx.cell_ref(2, 5), "C5")
  assert_eq(@moonxlsx.cell_ref(26, 100), "AA100")
}

///|
/// XML 转义应处理全部五种特殊字符，且避免双重转义。
test "XML 转义" {
  assert_eq(@moonxlsx.xml_escape("a<b"), "a&lt;b")
  assert_eq(@moonxlsx.xml_escape("a>b"), "a&gt;b")
  assert_eq(@moonxlsx.xml_escape("a&b"), "a&amp;b")
  assert_eq(@moonxlsx.xml_escape("a\"b"), "a&quot;b")
  assert_eq(@moonxlsx.xml_escape("a'b"), "a&apos;b")
  // & 必须最先转义，否则 &lt; 会变成 &amp;lt;
  assert_eq(@moonxlsx.xml_escape("&lt;"), "&amp;lt;")
  // 无需转义的文本原样返回
  assert_eq(@moonxlsx.xml_escape("中文"), "中文")
  assert_eq(@moonxlsx.xml_escape(""), "")
}

///|
/// CRC-32 应符合 IEEE 802.3 标准测试向量。
test "CRC32 标准向量" {
  assert_eq(@moonxlsx.crc32(b"123456789"), 0xCBF43926)
  assert_eq(@moonxlsx.crc32(b""), 0)
  assert_eq(@moonxlsx.crc32(b"a"), 0xE8B7BE43)
}
