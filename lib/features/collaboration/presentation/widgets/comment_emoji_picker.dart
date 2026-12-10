import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import 'package:flutter/material.dart';
import 'package:varian/app/widgets/ui_primitives.dart';
import 'package:varian/app/theme.dart';

class _EmojiCategory {
  final String id;
  final String label;
  final IconData icon;
  final List<({String emoji, String keywords})> items;

  const _EmojiCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.items,
  });
}

const List<_EmojiCategory> _emojiCategories = [
  _EmojiCategory(
    id: 'smileys',
    label: 'Smileys',
    icon: shadcn.LucideIcons.option,
    items: [
      (emoji: '😀', keywords: 'grinning smile happy'),
      (emoji: '😃', keywords: 'smiley happy joy'),
      (emoji: '😄', keywords: 'smile laugh happy'),
      (emoji: '😁', keywords: 'grin beaming'),
      (emoji: '😆', keywords: 'laughing xd'),
      (emoji: '😅', keywords: 'sweat smile relief'),
      (emoji: '😂', keywords: 'joy laugh tears funny'),
      (emoji: '🤣', keywords: 'rofl laugh funny'),
      (emoji: '😊', keywords: 'blush warm smile'),
      (emoji: '😇', keywords: 'innocent angel halo'),
      (emoji: '🙂', keywords: 'slight smile ok'),
      (emoji: '🙃', keywords: 'upside down silly'),
      (emoji: '😉', keywords: 'wink'),
      (emoji: '😌', keywords: 'relieved calm'),
      (emoji: '😍', keywords: 'heart eyes love'),
      (emoji: '🥰', keywords: 'smiling hearts adore love'),
      (emoji: '😘', keywords: 'kiss love'),
      (emoji: '😋', keywords: 'yum delicious'),
      (emoji: '😛', keywords: 'tongue playful'),
      (emoji: '😜', keywords: 'wink tongue crazy'),
      (emoji: '🤪', keywords: 'zany goofy'),
      (emoji: '🤨', keywords: 'raised eyebrow skeptical'),
      (emoji: '🧐', keywords: 'monocle inspect review'),
      (emoji: '🤓', keywords: 'nerd glasses smart'),
      (emoji: '😎', keywords: 'sunglasses cool'),
      (emoji: '🥸', keywords: 'disguise'),
      (emoji: '🤩', keywords: 'star struck wow'),
      (emoji: '🥳', keywords: 'party celebrate birthday'),
      (emoji: '😏', keywords: 'smirk'),
      (emoji: '😒', keywords: 'unamused'),
      (emoji: '😞', keywords: 'disappointed sad'),
      (emoji: '😔', keywords: 'pensive sad'),
      (emoji: '😟', keywords: 'worried'),
      (emoji: '😕', keywords: 'confused'),
      (emoji: '🙁', keywords: 'frown sad'),
      (emoji: '😣', keywords: 'persevere struggle'),
      (emoji: '😖', keywords: 'confounded'),
      (emoji: '😫', keywords: 'tired'),
      (emoji: '🥺', keywords: 'pleading puppy eyes'),
      (emoji: '😢', keywords: 'cry tear sad'),
      (emoji: '😭', keywords: 'sob crying loud'),
      (emoji: '😤', keywords: 'triumph huff'),
      (emoji: '😠', keywords: 'angry mad'),
      (emoji: '🤯', keywords: 'exploding head mind blown'),
      (emoji: '😳', keywords: 'flushed embarrassed'),
      (emoji: '😱', keywords: 'scream shocked'),
      (emoji: '🤔', keywords: 'thinking hmm consider'),
      (emoji: '🤭', keywords: 'oops giggle'),
      (emoji: '🤫', keywords: 'shush quiet secret'),
      (emoji: '🫡', keywords: 'salute respect yes'),
      (emoji: '🤗', keywords: 'hug warm'),
      (emoji: '😐', keywords: 'neutral'),
      (emoji: '😑', keywords: 'expressionless'),
      (emoji: '🙄', keywords: 'eye roll'),
      (emoji: '😬', keywords: 'grimace awkward'),
      (emoji: '😴', keywords: 'sleep zzz tired'),
    ],
  ),
  _EmojiCategory(
    id: 'gestures',
    label: 'Gestures',
    icon: shadcn.LucideIcons.penTool,
    items: [
      (emoji: '👍', keywords: 'thumbs up approve yes good ok'),
      (emoji: '👎', keywords: 'thumbs down reject no'),
      (emoji: '👏', keywords: 'clap applause bravo'),
      (emoji: '🙌', keywords: 'raised hands hooray celebrate'),
      (emoji: '🤝', keywords: 'handshake deal agree'),
      (emoji: '🙏', keywords: 'pray please thanks'),
      (emoji: '✌️', keywords: 'peace victory'),
      (emoji: '🤞', keywords: 'crossed fingers luck hope'),
      (emoji: '🤟', keywords: 'love you gesture'),
      (emoji: '🤘', keywords: 'rock on'),
      (emoji: '👌', keywords: 'ok hand perfect'),
      (emoji: '🤌', keywords: 'pinched fingers chef kiss'),
      (emoji: '👈', keywords: 'point left'),
      (emoji: '👉', keywords: 'point right'),
      (emoji: '👆', keywords: 'point up'),
      (emoji: '👇', keywords: 'point down'),
      (emoji: '☝️', keywords: 'index up note'),
      (emoji: '✋', keywords: 'raised hand stop high five'),
      (emoji: '👋', keywords: 'wave hello hi bye'),
      (emoji: '🤙', keywords: 'call me shaka'),
      (emoji: '💪', keywords: 'muscle strong flex'),
      (emoji: '✍️', keywords: 'writing note edit'),
      (emoji: '👀', keywords: 'eyes looking review watch'),
      (emoji: '👁️', keywords: 'eye see'),
      (emoji: '🧠', keywords: 'brain idea smart think'),
      (emoji: '👤', keywords: 'person user'),
      (emoji: '👥', keywords: 'people team group'),
      (emoji: '🫶', keywords: 'heart hands love'),
    ],
  ),
  _EmojiCategory(
    id: 'symbols',
    label: 'Symbols',
    icon: shadcn.LucideIcons.heart,
    items: [
      (emoji: '❤️', keywords: 'red heart love like'),
      (emoji: '🧡', keywords: 'orange heart'),
      (emoji: '💛', keywords: 'yellow heart'),
      (emoji: '💚', keywords: 'green heart'),
      (emoji: '💙', keywords: 'blue heart'),
      (emoji: '💜', keywords: 'purple heart'),
      (emoji: '🖤', keywords: 'black heart'),
      (emoji: '🤍', keywords: 'white heart'),
      (emoji: '💔', keywords: 'broken heart'),
      (emoji: '💖', keywords: 'sparkling heart'),
      (emoji: '✨', keywords: 'sparkles magic ai shine'),
      (emoji: '⭐', keywords: 'star favorite'),
      (emoji: '🌟', keywords: 'glowing star'),
      (emoji: '💫', keywords: 'dizzy star'),
      (emoji: '🔥', keywords: 'fire hot lit awesome'),
      (emoji: '💥', keywords: 'boom collision impact'),
      (emoji: '⚡', keywords: 'lightning zap fast'),
      (emoji: '💯', keywords: '100 perfect score'),
      (emoji: '✅', keywords: 'check mark done complete approved'),
      (emoji: '☑️', keywords: 'checkbox done'),
      (emoji: '❌', keywords: 'cross wrong cancel no'),
      (emoji: '❓', keywords: 'question help'),
      (emoji: '❗', keywords: 'exclamation alert important'),
      (emoji: '⚠️', keywords: 'warning caution'),
      (emoji: '🚫', keywords: 'prohibited blocked'),
      (emoji: '🔴', keywords: 'red circle'),
      (emoji: '🟠', keywords: 'orange circle'),
      (emoji: '🟡', keywords: 'yellow circle'),
      (emoji: '🟢', keywords: 'green circle'),
      (emoji: '🔵', keywords: 'blue circle'),
      (emoji: '🟣', keywords: 'purple circle'),
      (emoji: '💬', keywords: 'speech bubble comment chat'),
    ],
  ),
  _EmojiCategory(
    id: 'work',
    label: 'Work & Design',
    icon: shadcn.LucideIcons.pen,
    items: [
      (emoji: '💻', keywords: 'laptop computer code dev'),
      (emoji: '🖥️', keywords: 'desktop monitor screen'),
      (emoji: '📱', keywords: 'phone mobile'),
      (emoji: '🎨', keywords: 'palette art design color'),
      (emoji: '🖌️', keywords: 'paintbrush draw'),
      (emoji: '✏️', keywords: 'pencil edit sketch'),
      (emoji: '📝', keywords: 'memo note write'),
      (emoji: '📌', keywords: 'pin anchor'),
      (emoji: '📎', keywords: 'paperclip attachment file'),
      (emoji: '📐', keywords: 'ruler triangle geometry'),
      (emoji: '📊', keywords: 'bar chart analytics data'),
      (emoji: '📈', keywords: 'chart up growth'),
      (emoji: '📉', keywords: 'chart down'),
      (emoji: '📋', keywords: 'clipboard checklist'),
      (emoji: '📁', keywords: 'folder files'),
      (emoji: '📅', keywords: 'calendar schedule date'),
      (emoji: '⏰', keywords: 'alarm clock deadline'),
      (emoji: '🔔', keywords: 'bell notification'),
      (emoji: '🔒', keywords: 'lock secure private'),
      (emoji: '🔑', keywords: 'key access'),
      (emoji: '💡', keywords: 'lightbulb idea tip'),
      (emoji: '🔧', keywords: 'wrench fix tool'),
      (emoji: '⚙️', keywords: 'gear settings config'),
      (emoji: '🐛', keywords: 'bug issue debug'),
      (emoji: '📦', keywords: 'package ship release'),
      (emoji: '🎯', keywords: 'target goal bullseye'),
      (emoji: '🔍', keywords: 'search magnifying glass'),
      (emoji: '🏷️', keywords: 'tag label'),
    ],
  ),
  _EmojiCategory(
    id: 'celebration',
    label: 'Celebration',
    icon: shadcn.LucideIcons.sparkles,
    items: [
      (emoji: '🎉', keywords: 'party popper tada celebrate'),
      (emoji: '🎊', keywords: 'confetti ball'),
      (emoji: '🎈', keywords: 'balloon party'),
      (emoji: '🎁', keywords: 'gift present'),
      (emoji: '🏆', keywords: 'trophy winner award'),
      (emoji: '🥇', keywords: 'gold medal first'),
      (emoji: '🥈', keywords: 'silver medal second'),
      (emoji: '🥉', keywords: 'bronze medal third'),
      (emoji: '🏅', keywords: 'medal sports'),
      (emoji: '🎮', keywords: 'game controller'),
      (emoji: '🎲', keywords: 'dice random'),
      (emoji: '🧩', keywords: 'puzzle piece'),
      (emoji: '🎵', keywords: 'music note'),
      (emoji: '🎶', keywords: 'music notes'),
      (emoji: '🎬', keywords: 'clapper board video movie'),
      (emoji: '📷', keywords: 'camera photo'),
    ],
  ),
  _EmojiCategory(
    id: 'food',
    label: 'Food & Drink',
    icon: shadcn.LucideIcons.grid3x3,
    items: [
      (emoji: '☕', keywords: 'coffee cafe cup'),
      (emoji: '🍵', keywords: 'tea matcha'),
      (emoji: '🧋', keywords: 'boba bubble tea'),
      (emoji: '🥂', keywords: 'cheers champagne toast'),
      (emoji: '🍕', keywords: 'pizza'),
      (emoji: '🍔', keywords: 'burger'),
      (emoji: '🍟', keywords: 'fries'),
      (emoji: '🌮', keywords: 'taco'),
      (emoji: '🍜', keywords: 'ramen noodles'),
      (emoji: '🍣', keywords: 'sushi'),
      (emoji: '🍩', keywords: 'donut'),
      (emoji: '🍪', keywords: 'cookie'),
      (emoji: '🎂', keywords: 'birthday cake'),
      (emoji: '🍰', keywords: 'cake slice'),
      (emoji: '🍎', keywords: 'apple fruit'),
      (emoji: '🥑', keywords: 'avocado'),
    ],
  ),
  _EmojiCategory(
    id: 'nature',
    label: 'Nature',
    icon: shadcn.LucideIcons.grid3x3,
    items: [
      (emoji: '🐶', keywords: 'dog puppy'),
      (emoji: '🐱', keywords: 'cat kitty'),
      (emoji: '🦊', keywords: 'fox'),
      (emoji: '🐻', keywords: 'bear'),
      (emoji: '🐼', keywords: 'panda'),
      (emoji: '🦁', keywords: 'lion'),
      (emoji: '🦄', keywords: 'unicorn magic'),
      (emoji: '🐝', keywords: 'bee'),
      (emoji: '🦋', keywords: 'butterfly'),
      (emoji: '🐙', keywords: 'octopus'),
      (emoji: '🌈', keywords: 'rainbow'),
      (emoji: '☀️', keywords: 'sun sunny'),
      (emoji: '🌙', keywords: 'moon night'),
      (emoji: '❄️', keywords: 'snow cold'),
      (emoji: '🌸', keywords: 'cherry blossom flower'),
      (emoji: '🌿', keywords: 'herb leaf plant'),
    ],
  ),
  _EmojiCategory(
    id: 'travel',
    label: 'Travel',
    icon: shadcn.LucideIcons.rocket,
    items: [
      (emoji: '🚀', keywords: 'rocket launch ship fast'),
      (emoji: '✈️', keywords: 'airplane flight travel'),
      (emoji: '🛸', keywords: 'ufo space'),
      (emoji: '🚗', keywords: 'car'),
      (emoji: '🚲', keywords: 'bike bicycle'),
      (emoji: '⛵', keywords: 'sailboat'),
      (emoji: '🏠', keywords: 'house home'),
      (emoji: '🏢', keywords: 'office building'),
      (emoji: '🏗️', keywords: 'construction build wip'),
      (emoji: '🗺️', keywords: 'map world'),
      (emoji: '🧭', keywords: 'compass explore'),
      (emoji: '🏔️', keywords: 'mountain'),
      (emoji: '🏝️', keywords: 'island beach'),
      (emoji: '🌆', keywords: 'cityscape sunset'),
      (emoji: '🎡', keywords: 'ferris wheel'),
      (emoji: '🌍', keywords: 'earth globe'),
    ],
  ),
];

/// Opens a compact, searchable, categorized Google/Keyboard-style emoji picker
/// and returns the selected emoji string (or null if dismissed).
Future<String?> showCommentEmojiPicker(BuildContext context) {
  return showUiDialog<String>(
    context: context,
    barrierColor: Colors.transparent,
    builder: (dialogContext) => const _CommentEmojiPickerDialog(),
  );
}

class _CommentEmojiPickerDialog extends StatefulWidget {
  const _CommentEmojiPickerDialog();

  @override
  State<_CommentEmojiPickerDialog> createState() =>
      _CommentEmojiPickerDialogState();
}

class _CommentEmojiPickerDialogState extends State<_CommentEmojiPickerDialog> {
  final _searchController = TextEditingController();
  int _selectedCategoryIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> _visibleEmojis() {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) {
      return _emojiCategories[_selectedCategoryIndex].items
          .map((item) => item.emoji)
          .toList(growable: false);
    }
    final matches = <String>[];
    for (final category in _emojiCategories) {
      for (final item in category.items) {
        if (item.emoji.contains(query) ||
            item.keywords.contains(query) ||
            category.label.toLowerCase().contains(query)) {
          matches.add(item.emoji);
        }
      }
    }
    return matches;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.appTokens;
    final emojis = _visibleEmojis();
    final isSearching = _searchController.text.trim().isNotEmpty;

    return UiDialog(
      semanticsLabel: 'Choose emoji',
      constraints: const BoxConstraints(maxWidth: 316, maxHeight: 332),
      builder: (context, _) => Container(
        key: const ValueKey('comment-emoji-picker-dialog'),
        width: 316,
        height: 332,
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.panel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: tokens.panelBorder,
                  width: AppBorder.thin,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    shadcn.LucideIcons.search,
                    size: 15,
                    color: tokens.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: shadcn.TextField(
                      key: const ValueKey('comment-emoji-search-field'),
                      controller: _searchController,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall!.copyWith(color: tokens.text),
                      placeholder: Text(
                        'Search emoji...',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      border: const Border.fromBorderSide(BorderSide.none),
                      filled: false,
                      padding: EdgeInsets.zero,
                      cursorColor: tokens.accent,
                    ),
                  ),
                  if (isSearching)
                    UiPressable(
                      onTap: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      child: Icon(
                        shadcn.LucideIcons.x,
                        size: 14,
                        color: tokens.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (!isSearching) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < _emojiCategories.length; i++)
                    Tooltip(
                      message: _emojiCategories[i].label,
                      child: UiPressable(
                        key: ValueKey(
                          'comment-emoji-tab-${_emojiCategories[i].id}',
                        ),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _selectedCategoryIndex = i),
                        child: Container(
                          width: 34,
                          height: 28,
                          decoration: BoxDecoration(
                            color: _selectedCategoryIndex == i
                                ? tokens.accent.withValues(alpha: 0.18)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            _emojiCategories[i].icon,
                            size: 16,
                            color: _selectedCategoryIndex == i
                                ? tokens.accent
                                : tokens.textMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 4),
                child: Text(
                  _emojiCategories[_selectedCategoryIndex].label,
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            Expanded(
              child: emojis.isEmpty
                  ? Center(
                      child: Text(
                        'No emoji found',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    )
                  : GridView.builder(
                      itemCount: emojis.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 2,
                            crossAxisSpacing: 2,
                          ),
                      itemBuilder: (context, index) {
                        final emoji = emojis[index];
                        return UiPressable(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => Navigator.of(context).pop(emoji),
                          child: Center(
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 20),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
