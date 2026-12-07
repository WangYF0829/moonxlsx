///|
/// 端到端验证辅助：把生成的 xlsx 以十六进制 dump 到 stdout。
///
/// 用法：
/// ```bash
/// moon run cmd/dump > /tmp/dump.txt
/// ```
///
/// 外部脚本 `scripts/verify.py` 读取这份 dump，还原成二进制文件后
/// 用 Python openpyxl 打开验证。
///
/// 之所以走「hex dump → 外部脚本还原」这条路，而不是在 MoonBit 里
/// 直接写文件：
///
/// 1. `moonbitlang/core` 不含文件系统 API，写文件需要外部依赖，
///    而本库刻意保持零依赖。
/// 2. C FFI（`fopen`/`fwrite`）只在 native 后端可用，
///    本机没有可用的系统 C 编译器（tcc 缺 Windows SDK 头文件）。
///
/// hex dump 是纯计算，任何后端都能跑，且能被外部工具无损还原。

///|
fn main {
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
    @lib.Row::from_values(5, [
      @lib.text("赵六"),
      @lib.text("数学"),
      @lib.empty(),
      @lib.empty(),
    ]),
  ])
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
  let bytes = @lib.to_xlsx(@lib.Workbook::new([scores, notes]))
  // 标记行，外部脚本据此定位数据
  println("HEXDUMP_BEGIN")
  for i = 0; i < bytes.length(); i = i + 1 {
    println(hex2(bytes[i].to_int()))
  }
  println("HEXDUMP_END")
}
