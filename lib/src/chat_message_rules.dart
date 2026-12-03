const chatEditWindow = Duration(minutes: 15);
const chatUndoWindow = Duration(minutes: 2);
const chatEditLimit = 5;
const chatReactions = {
  '❤️': 'Heart',
  '👍': 'Thumbs up',
  '👎': 'Thumbs down',
  '😂': 'Laugh',
  '‼️': 'Emphasis',
  '❓': 'Question',
};

bool withinChatWindow(DateTime date, DateTime now, Duration window) {
  final age = now.difference(date);
  return !age.isNegative && age <= window;
}
