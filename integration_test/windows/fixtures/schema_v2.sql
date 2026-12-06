-- schema v2 的建表 DDL，从真 v2 隔离库原样导出（2026-12-07，
-- 源库 .audit\evidence\collect\20261207-015226-windows-drive\db\collect-1.sqlite，
-- user_version = 2）。迁移测试用它预置旧版本库，再让新版 App 走真实迁移。
-- sqlite_sequence 由 AUTOINCREMENT 自动建，不在导出与执行范围。
CREATE TABLE "task_items" ("id" TEXT NOT NULL, "kind" TEXT NOT NULL, "title" TEXT NOT NULL, "note" TEXT NULL, "parentID" TEXT NULL, "status" TEXT NOT NULL, "scheduledAt" INTEGER NULL, "estimatedMinutes" INTEGER NULL, "recurrenceDays" INTEGER NULL, "trashedAt" INTEGER NULL, "ekEventIdentifier" TEXT NULL, "hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL, PRIMARY KEY ("id"), FOREIGN KEY (parentID) REFERENCES task_items (id) ON DELETE SET NULL);
CREATE TABLE "tags" ("id" TEXT NOT NULL, "name" TEXT NOT NULL, "parentID" TEXT NULL, "isGroup" INTEGER NOT NULL CHECK ("isGroup" IN (0, 1)), "deleted" INTEGER NOT NULL DEFAULT 0 CHECK ("deleted" IN (0, 1)), "hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "item_tags" ("itemID" TEXT NOT NULL, "tagID" TEXT NOT NULL, "hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL, PRIMARY KEY ("itemID", "tagID"));
CREATE TABLE "tombstones" ("recordType" TEXT NOT NULL, "recordID" TEXT NOT NULL, "hlc" TEXT NOT NULL, "deletedAt" INTEGER NOT NULL, PRIMARY KEY ("recordType", "recordID"));
CREATE TABLE "sync_peers" ("peerID" TEXT NOT NULL, "displayName" TEXT NULL, "platform" TEXT NULL, "lastSyncHLC" TEXT NULL, "lastSyncAt" INTEGER NULL, PRIMARY KEY ("peerID"));
CREATE TABLE "sync_log" ("seq" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "at" INTEGER NOT NULL, "direction" TEXT NOT NULL, "peerID" TEXT NULL, "recordType" TEXT NOT NULL, "recordID" TEXT NOT NULL, "action" TEXT NOT NULL, "detail" TEXT NULL);
CREATE TABLE "local_meta" ("key" TEXT NOT NULL, "value" TEXT NOT NULL, PRIMARY KEY ("key"));
PRAGMA user_version = 2;
