import 'package:flutter_test/flutter_test.dart';
import 'package:msu_wellbeing/features/auth/presentation/controllers/auth_controller.dart';
import 'package:msu_wellbeing/features/chat/data/models/chat_message_dto.dart';
import 'package:msu_wellbeing/features/chat/presentation/controllers/chat_controller.dart';

import '../../../helpers/fakes.dart';
import '../../../helpers/pump_app.dart';

void main() {
  test(
    'restores latest conversation from server when local history is empty',
    () async {
      ChatMockSource.reset();
      ChatMockSource.serverHistory.addAll([
        ChatMessageDto(
          id: 'srv_1',
          role: 'user',
          text: 'Halo dari perangkat lain',
          createdAt: DateTime.utc(2026, 12, 10, 9),
          conversationId: 'conv_cloud',
        ),
        ChatMessageDto(
          id: 'srv_2',
          role: 'assistant',
          text: 'Halo! Senang bertemu lagi.',
          createdAt: DateTime.utc(2026, 12, 10, 9, 0, 2),
          conversationId: 'conv_cloud',
        ),
      ]);

      final deps = await TestDeps.signedIn();
      final container = deps.container();
      await container.read(authControllerProvider.future);
      final state = await container.read(chatControllerProvider.future);

      expect(state.messages, hasLength(2));
      expect(state.messages.first.text, 'Halo dari perangkat lain');
      expect(state.conversationId, 'conv_cloud');
    },
  );
}
