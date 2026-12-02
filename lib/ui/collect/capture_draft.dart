/// 收集面板草稿（collect.md capture-panel：草稿跨收起保留）。
/// 由壳层持有并传给收集页：进判断页再回来时收集页重建，草稿仍在内存里。
class CaptureDraft {
  String title = '';
  String note = '';
}
