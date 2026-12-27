import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/app_button.dart';
import '../../shell/desktop.dart';
import '../discover/discover_data.dart';
import 'inbox_data.dart';
import 'conversation_screen.dart';
import 'inbox_screen.dart';

/// The inbox on a desktop: the chat list on the left and the open chat on
/// the right. Shown for the Inbox tab and for any chat that's opened.
class InboxSplit extends StatelessWidget {
  const InboxSplit({this.selected, super.key});

  /// The open chat, or null for "pick a chat".
  final String? selected;

  static const _listWidth = 380.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    Widget sized(double width, Widget child) => SizedBox(
      width: width,
      child: ClipRect(
        child: MediaQuery(
          data: media.copyWith(size: Size(width, media.size.height)),
          child: child,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final rest = box.maxWidth - _listWidth - 0.5;
        return Row(
          children: [
            // Material: the list normally sits in the tab shell's Scaffold.
            sized(
              _listWidth,
              Material(
                color: AppColors.bg,
                child: const InboxScreen(pane: true),
              ),
            ),
            Container(width: 0.5, color: AppColors.line),
            sized(
              rest,
              selected == null
                  ? const _PickAChat()
                  : ConversationScreen(
                      selected!,
                      pane: true,
                      key: ValueKey(selected),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// The route for a chat: on a desktop it opens inside the inbox.
class ChatRoute extends StatelessWidget {
  const ChatRoute(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) =>
      Desktop.of(context) ? InboxSplit(selected: id) : ConversationScreen(id);
}

class _PickAChat extends ConsumerWidget {
  const _PickAChat();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // No chats at all yet: say how to start one, not "choose" from none.
    final none = ref
        .watch(conversationsProvider)
        .where((c) => !c.deleted)
        .isEmpty;
    return ColoredBox(
      color: AppColors.bg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.messageCircle, size: 40, color: AppColors.text2),
              const SizedBox(height: 14),
              Text(
                none ? 'No messages yet' : 'Choose a chat',
                style: AppText.sectionTitle.copyWith(color: AppColors.text),
              ),
              const SizedBox(height: 6),
              Text(
                none
                    ? 'Find someone in Discover and press Message on their '
                          'profile. Replies to your roles land here too.'
                    : 'Your messages open here.',
                textAlign: TextAlign.center,
                style: AppText.meta,
              ),
              if (none) ...[
                const SizedBox(height: 18),
                AppButton(
                  'Find people',
                  icon: LucideIcons.search,
                  onTap: () {
                    ref
                        .read(discoverViewProvider.notifier)
                        .set(DiscoverView.people);
                    context.go('/discover');
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
