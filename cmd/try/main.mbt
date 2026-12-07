///|
/// 手动测试 playground：改这里的代码，然后 `moon run cmd/try` 看结果。
///
/// ## 用法
///
/// ```bash
/// cd moonxlsx
/// moon run cmd/try > dump.txt
/// python scripts/verify.py dump.txt mytest.xlsx
/// # 然后用 Excel / WPS / LibreOffice 打开 mytest.xlsx
/// ```
///
/// ## 怎么改
///
/// 直接改下面的 `build_workbook()` 函数：
/// - 改工作表名、增删工作表
/// - 改单元格内容（`text` / `number` / `bool` / `empty`）
/// - 增删行（注意行号从 1 开始，且要连续）
///
/// ## 预期
///
/// `scripts/verify.py` 只校验固定的 demo 数据（成绩表/备注），
/// 所以你改了数据后它会报「工作表名不符」或「单元格值不符」——
/// **这是正常的**。看第 2 步的 ZIP 结构校验 + 用 Excel 打开即可。
/// 想校验自定义数据，改 `scripts/verify.py` 里的 `expected_sheets` 和 `checks`。

///|
fn main {
  let wb = build_workbook()
  let bytes = @lib.to_xlsx(wb)

  // 摘要输出在 HEXDUMP_BEGIN 之前，verify.py 会跳过标记外的行
  println("工作表数：" + wb.sheets.length().to_string())
  println("字节数：" + bytes.length().to_string())
  for s in wb.sheets {
    println("  - 「" + s.name + "」" + s.rows.length().to_string() + " 行")
  }
  println("")

  println("HEXDUMP_BEGIN")
  for i = 0; i < bytes.length(); i = i + 1 {
    println(hex2(bytes[i].to_int()))
  }
  println("HEXDUMP_END")
}

///|
/// 在这里定义你的测试数据。
fn build_workbook() -> @lib.Workbook {
  // ---- 第一张表 ----
  let sheet1 = @lib.Sheet::new("我的表格", [
    @lib.Row::from_values(1, [
      @lib.text("项目"),
      @lib.text("数值"),
      @lib.text("标志"),
    ]),
    @lib.Row::from_values(2, [
      @lib.text("苹果"),
      @lib.number(3.5),
      @lib.bool(true),
    ]),
    @lib.Row::from_values(3, [
      @lib.text("香蕉"),
      @lib.number(12.0),
      @lib.bool(false),
    ]),
    // 空单元格
    @lib.Row::from_values(4, [@lib.text("橙子"), @lib.empty(), @lib.empty()]),
  ])

  // ---- 第二张表：特殊字符与边界值 ----
  let sheet2 = @lib.Sheet::new("边界测试", [
    @lib.Row::from_values(1, [@lib.text("场景"), @lib.text("值")]),
    @lib.Row::from_values(2, [
      @lib.text("XML 特殊字符"),
      @lib.text("<tag> & \"引号\" '单引号'"),
    ]),
    @lib.Row::from_values(3, [
      @lib.text("中文"),
      @lib.text("中文字符测试"),
    ]),
    @lib.Row::from_values(4, [@lib.text("负数"), @lib.number(-3.14)]),
    @lib.Row::from_values(5, [@lib.text("零"), @lib.number(0.0)]),
    @lib.Row::from_values(6, [@lib.text("大数"), @lib.number(1234567890.0)]),
    @lib.Row::from_values(7, [@lib.text("小数"), @lib.number(0.000001)]),
    @lib.Row::from_values(8, [
      @lib.text("长文本"),
      @lib.text(
        "这是一段比较长的文本，用来测试 Excel 的显示是否正常。",
      ),
    ]),
  ])

  // ---- 第三张表：列数超过 Z（测试 AA 列名）----
  let wide_cells : Array[@lib.CellValue] = []
  for i = 0; i < 30; i = i + 1 {
    wide_cells.push(@lib.text(@lib.col_to_name(i)))
  }
  let sheet3 = @lib.Sheet::new("宽表", [
    @lib.Row::from_values(1, wide_cells),
    @lib.Row::from_values(2, wide_cells),
  ])

  @lib.Workbook::new([sheet1, sheet2, sheet3])
}

///|
/// 把一个字节转成两位小写十六进制字符串。
///
/// 注意：`Char::to_string()` 返回的是码点的十进制数字而非字符，
/// `String` 下标返回的也不是 `Char`，所以要先 `to_array()`。
fn hex2(v : Int32) -> String {
  let digits = "0123456789abcdef".to_array()
  let hi = (v >> 4) & 0xF
  let lo = v & 0xF
  let sb = StringBuilder()
  sb.write_char(digits[hi])
  sb.write_char(digits[lo])
  sb.to_string()
}
