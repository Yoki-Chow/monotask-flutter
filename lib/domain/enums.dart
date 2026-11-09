/// kind：事务归属，六值。值名与 contracts/schema.md 的 TEXT 值一致，
/// drift textEnum 按 name 落库，两端与同步报文共用同一拼写。
enum Kind { inbox, project, action, someday, waiting, reference }

/// status：生命周期，五值。垃圾箱 = trashed，无独立 isDeleted。
enum Status { inbox, active, completed, archived, trashed }
