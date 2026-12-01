import 'package:flutter_test/flutter_test.dart';
import 'package:grahvarta_astrology/services/chat_tools_service.dart';

// AA-REQ-07: quick replies / welcome message placeholders
void main() {
  test('{name} becomes the user\'s first name and {astrologer} the astrologer', () {
    final t = ChatToolsService.fillWelcome('Namaste {name}, I am {astrologer}. How can I help?',
        userName: 'Priya Sharma', astrologerName: 'Acharya Dev');
    expect(t, 'Namaste Priya, I am Acharya Dev. How can I help?');
  });
  test('missing user name falls back to "there"', () {
    expect(ChatToolsService.fillWelcome('Hi {name}!', userName: '  ', astrologerName: 'A'), 'Hi there!');
  });
}
