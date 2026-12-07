///|
/// ZIP 归档写入器（Store 模式，不压缩）。
///
/// ## 为什么自己实现而不用现成的 zip 包
///
/// 1. **零依赖**：不引入任何外部包，验收环境只需标准库。
/// 2. **降低风险**：Store（不压缩）模式的 ZIP 结构非常简单，
///    只有本地文件头 + 数据 + 中央目录 + 结束记录，逻辑清晰不易出错。
/// 3. **够用**：xlsx 规范允许条目使用 Store 模式，Excel / LibreOffice /
///    Python openpyxl 都能正常读取。压缩只是体积优化，不影响功能。
///
/// ## ZIP 格式要点（PKZIP APPNOTE）
///
/// ```text
/// [本地文件头 30+n] [文件数据]      ← 每个条目
/// [中央目录头 46+n]                ← 每个条目
/// [中央目录结束记录 22]             ← 全局一份
/// ```
///
/// 所有多字节整数均为**小端序**。

///|
/// ZIP 归档中的一个条目：文件名与内容。
#derive(Debug)
pub struct ZipEntry {
  /// 条目名，使用 `/` 分隔目录，如 `xl/worksheets/sheet1.xml`
  name : String
  /// 条目内容
  data : Bytes
}

///|
/// 创建一个条目。
pub fn ZipEntry::new(name : String, data : Bytes) -> ZipEntry {
  { name, data, }
}

///|
/// 小端序写入 16 位无符号整数到缓冲区。
fn write_u16(buf : @buffer.Buffer, v : Int32) -> Unit {
  buf.write_byte((v & 0xFF).to_byte())
  buf.write_byte(((v >> 8) & 0xFF).to_byte())
}

///|
/// 小端序写入 32 位无符号整数到缓冲区。
fn write_u32(buf : @buffer.Buffer, v : UInt32) -> Unit {
  buf.write_byte((v & 0xFF).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 8) & 0xFF).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 16) & 0xFF).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 24) & 0xFF).reinterpret_as_int().to_byte())
}

///|
/// MS-DOS 时间/日期格式转换。
///
/// ZIP 使用 MS-DOS 格式记录修改时间：日期占 16 位（年-1980 占 7 位、
/// 月占 4 位、日占 5 位），时间占 16 位（时 5 位、分 6 位、秒/2 占 5 位）。
///
/// 这里固定使用一个确定的合法时间（1980-01-01 00:00:00），
/// 这样输出是**可复现**的——相同输入产生逐字节相同的文件，
/// 便于测试做字节级比对。
fn dos_datetime() -> (Int32, Int32) {
  // 日期：(0 << 9) | (1 << 5) | 1 = 33
  (33, 0)
}

///|
/// 把一组条目打包成 ZIP 归档字节流。
///
/// ## 参数
/// - `entries`：条目列表，顺序即在归档中的顺序
///
/// ## 返回
/// 完整的 ZIP 文件字节流，可直接写入磁盘。
pub fn build_zip(entries : Array[ZipEntry]) -> Bytes {
  let buf = Buffer()
  // 记录每个条目的本地头偏移量，供中央目录使用
  let offsets : Array[Int32] = []
  let (dos_date, dos_time) = dos_datetime()
  for entry in entries {
    offsets.push(buf.length())
    let name_bytes = @utf8.encode(entry.name)
    let crc = crc32(entry.data)
    // ---- 本地文件头（Local File Header，30 字节 + 文件名）----
    buf.write_bytesview(b"PK\x03\x04") // 签名 0x04034b50
    write_u16(buf, 20) // 解压所需版本 2.0
    write_u16(buf, 0x0800) // 通用标志位：bit 11 = UTF-8 文件名
    write_u16(buf, 0) // 压缩方法 0 = Store（不压缩）
    write_u16(buf, dos_time)
    write_u16(buf, dos_date)
    write_u32(buf, crc)
    write_u32(buf, entry.data.length().reinterpret_as_uint()) // 压缩后大小
    write_u32(buf, entry.data.length().reinterpret_as_uint()) // 原始大小
    write_u16(buf, name_bytes.length()) // 文件名长度
    write_u16(buf, 0) // 扩展字段长度
    buf.write_bytesview(name_bytes)
    // ---- 文件数据 ----
    buf.write_bytesview(entry.data)
  }
  // ---- 中央目录（Central Directory）----
  let cd_start = buf.length()
  for i = 0; i < entries.length(); i = i + 1 {
    let entry = entries[i]
    let name_bytes = @utf8.encode(entry.name)
    let crc = crc32(entry.data)
    buf.write_bytesview(b"PK\x01\x02") // 签名 0x02014b50
    write_u16(buf, 20) // 创建版本
    write_u16(buf, 20) // 解压所需版本
    write_u16(buf, 0x0800) // 通用标志位：UTF-8
    write_u16(buf, 0) // 压缩方法 Store
    write_u16(buf, dos_time)
    write_u16(buf, dos_date)
    write_u32(buf, crc)
    write_u32(buf, entry.data.length().reinterpret_as_uint())
    write_u32(buf, entry.data.length().reinterpret_as_uint())
    write_u16(buf, name_bytes.length())
    write_u16(buf, 0) // 扩展字段长度
    write_u16(buf, 0) // 文件注释长度
    write_u16(buf, 0) // 起始磁盘号
    write_u16(buf, 0) // 内部文件属性
    write_u32(buf, 0) // 外部文件属性
    write_u32(buf, offsets[i].reinterpret_as_uint()) // 本地头偏移
    buf.write_bytesview(name_bytes)
  }
  let cd_size = buf.length() - cd_start
  // ---- 中央目录结束记录（End of Central Directory，22 字节）----
  buf.write_bytesview(b"PK\x05\x06") // 签名 0x06054b50
  write_u16(buf, 0) // 当前磁盘号
  write_u16(buf, 0) // 中央目录起始磁盘号
  write_u16(buf, entries.length()) // 本磁盘条目数
  write_u16(buf, entries.length()) // 总条目数
  write_u32(buf, cd_size.reinterpret_as_uint()) // 中央目录大小
  write_u32(buf, cd_start.reinterpret_as_uint()) // 中央目录偏移
  write_u16(buf, 0) // 注释长度
  buf.to_bytes()
}

///|
/// 空归档应只包含 22 字节的结束记录。
test "build_zip 空归档" {
  let z = build_zip([])
  assert_eq(z.length(), 22)
  // 签名 PK\x05\x06
  assert_eq(z[0], b'P')
  assert_eq(z[1], b'K')
  assert_eq(z[2], b'\x05')
  assert_eq(z[3], b'\x06')
}

///|
/// 单条目归档：本地头 + 数据 + 中央目录头 + 结束记录。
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
