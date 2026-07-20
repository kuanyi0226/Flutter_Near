enum CafeInteractionAction {
  wave(id: 'wave', label: '打招呼', feedback: '你向對面揮手打招呼'),
  nod(id: 'nod', label: '點頭', feedback: '你向對面點了點頭'),
  smile(id: 'smile', label: '微笑', feedback: '你向對面露出微笑'),
  toast(id: 'toast', label: '乾杯', feedback: '你向對面舉杯致意');

  final String id;
  final String label;
  final String feedback;

  const CafeInteractionAction({
    required this.id,
    required this.label,
    required this.feedback,
  });

  static CafeInteractionAction? fromId(String? id) {
    for (final action in values) {
      if (action.id == id) return action;
    }
    return null;
  }
}
