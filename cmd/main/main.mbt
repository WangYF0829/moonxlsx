///|
/// moonxlsx 示例程序：生成一份成绩表 xlsx 并打印结构摘要。
///
/// 运行方式（在项目根目录）：
/// ```bash
/// moon run cmd/main
/// ```
///
/// ## 关于输出文件
///
/// 本程序只演示「生成字节流」，不落盘。原因有两个：
///
/// 1. MoonBit 核心库（`moonbitlang/core`）不含文件系统 API，
///    写文件需要引入外部依赖；本库刻意保持**零依赖**。
/// 2. 写文件通常用 C FFI（`fopen`/`fwrite`），但 `extern "C"`
///    只在 native 后端可用，在 wasm / js 后端会编译失败。
///
/// 落盘方式见项目根目录的 `scripts/verify.py`：它读取本库生成的
/// 字节流，由外部脚本写出并用 openpyxl 验证。

///|
fn main {
  // 第一张表：成绩表，覆盖文本 / 数值 / 布尔 / 空值四种单元格类型
  let scores = @lib.Sheet::new("成绩表", [
    @lib.Row::from_values(1, [
      @lib.text("姓名"),
      @lib.text("科目"),
      @lib.text("分数"),
      @lib.text("及格"),
    ]),
    @lib.Row::from_values(2, [
      @lib.text("张三"),
      @lib.text("数学"),
      @lib.number(95.0),
      @lib.bool(true),
    ]),
    @lib.Row::from_values(3, [
      @lib.text("李四"),
      @lib.text("数学"),
      @lib.number(58.5),
      @lib.bool(false),
    ]),
    @lib.Row::from_values(4, [
      @lib.text("王五"),
      @lib.text("数学"),
      @lib.number(72.0),
      @lib.bool(true),
    ]),
    // 空单元格：演示 empty 类型
    @lib.Row::from_values(5, [
      @lib.text("赵六"),
      @lib.text("数学"),
      @lib.empty(),
      @lib.empty(),
    ]),
  ])

  // 第二张表：验证多工作表与特殊字符转义
  let notes = @lib.Sheet::new("备注", [
    @lib.Row::from_values(1, [@lib.text("项目"), @lib.text("说明")]),
    @lib.Row::from_values(2, [
      @lib.text("转义测试"),
      @lib.text("含特殊字符：<tag> & \"引号\" '单引号'"),
    ]),
    @lib.Row::from_values(3, [
      @lib.text("中文"),
      @lib.text("中文字符正常显示"),
    ]),
    @lib.Row::from_values(4, [@lib.text("负数"), @lib.number(-3.14)]),
    @lib.Row::from_values(5, [@lib.text("大数"), @lib.number(1234567890.0)]),
  ])

  let wb = @lib.Workbook::new([scores, notes])
  let bytes = @lib.to_xlsx(wb)

  println("=== moonxlsx 演示 ===")
  println("工作表数量：" + wb.sheets.length().to_string())
  println("xlsx 字节数：" + bytes.length().to_string())
  println("")

  // 打印各工作表概要
  for s in wb.sheets {
    println(
      "--- 工作表「" +
      s.name +
      "」：" +
      s.rows.length().to_string() +
      " 行",
    )
  }
  println("")
  println(
    "列名转换：A=" +
    @lib.col_to_name(0) +
    "  Z=" +
    @lib.col_to_name(25) +
    "  AA=" +
    @lib.col_to_name(26),
  )
  println("单元格引用：" + @lib.cell_ref(2, 5))
  println("")
  println("XML 转义：")
  println("  输入：<tag> & \"q\"")
  println("  输出：" + @lib.xml_escape("<tag> & \"q\""))
  println("")
  println("ZIP 签名（前 4 字节，应为 80 75 3 4 = PK\\x03\\x04）：")
  println(
    "  " +
    bytes[0].to_int().to_string() +
    " " +
    bytes[1].to_int().to_string() +
    " " +
    bytes[2].to_int().to_string() +
    " " +
    bytes[3].to_int().to_string(),
  )
  println("")
  println("生成完成。落盘与 openpyxl 验证见 scripts/verify.py")
}
