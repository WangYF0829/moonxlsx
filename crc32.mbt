///|
/// CRC-32 (IEEE 802.3) — ZIP 归档格式要求每个条目带 CRC-32 校验。
///
/// 实现采用标准反射多项式 0xEDB88320 的逐位算法，不查表。
/// 理由：查表法需要 256 项的常量表，代码体积大且对正确性没有额外帮助；
/// 逐位实现只有 8 行循环，逻辑一目了然，且性能对当前规模（MB 级以内）足够。

///|
/// 计算字节序列的 CRC-32 校验值。
pub fn crc32(data : Bytes) -> UInt32 {
  let mut crc : UInt32 = 0xFFFFFFFF
  for i = 0; i < data.length(); i = i + 1 {
    crc = crc ^ data[i].to_uint()
    for _bit = 0; _bit < 8; _bit = _bit + 1 {
      // 取最低位判断：1 则右移后异或多项式，0 则仅右移
      if (crc & 1) == 1 {
        crc = (crc >> 1) ^ 0xEDB88320
      } else {
        crc = crc >> 1
      }
    }
  }
  // 最终取反
  crc ^ 0xFFFFFFFF
}

///|
/// 标准测试向量：CRC-32("123456789") 应为 0xCBF43926。
/// 这是 IEEE 802.3 规定的校验值，用来确认实现没有偏差。
test "crc32 标准测试向量" {
  let data = b"123456789"
  assert_eq(crc32(data), 0xCBF43926)
}

///|
/// 空输入的 CRC-32 应为 0。
test "crc32 空输入" {
  assert_eq(crc32(b""), 0)
}

///|
/// 单字节输入：CRC-32("a") 的已知值为 0xE8B7BE43。
test "crc32 单字节" {
  assert_eq(crc32(b"a"), 0xE8B7BE43)
}
