///|
/// 把一个字节转成两位小写十六进制字符串。
///
/// ## 实现要点
///
/// 1. `Char::to_string()` 返回的是**码点的十进制数字**，不是字符本身
///    （例如 `'5'.to_string()` 得到 `"53"`），所以不能用它拼字符串。
/// 2. `String` 的下标 `s[i]` 在当前版本返回的也不是 `Char`，
///    需要先 `to_array()` 转成 `Array[Char]` 再按下标取。
fn hex2(v : Int32) -> String {
  let digits = "0123456789abcdef".to_array()
  let hi = (v >> 4) & 0xF
  let lo = v & 0xF
  let sb = StringBuilder()
  sb.write_char(digits[hi])
  sb.write_char(digits[lo])
  sb.to_string()
}
