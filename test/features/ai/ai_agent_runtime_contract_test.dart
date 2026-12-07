import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/ai/data/ai_agent_runtime_contract.dart';

void main() {
  group('AIAgentSessionConfigOption', () {
    test('parses select groups, boolean values, and their labels', () {
      final options = AIAgentSessionConfigOption.parseList([
        {
          'id': 'model',
          'name': 'Model',
          'category': 'model',
          'type': 'select',
          'currentValue': 'model-fast',
          'options': [
            {
              'group': 'recommended',
              'name': 'Recommended',
              'options': [
                {'value': 'model-fast', 'name': 'Fast'},
                {'value': 'model-smart', 'name': 'Smart'},
              ],
            },
          ],
        },
        {
          'id': 'fast_mode',
          'name': 'Fast mode',
          'type': 'boolean',
          'currentValue': true,
        },
      ]);

      expect(options, hasLength(2));
      expect(options.first.currentLabel, 'Fast');
      expect(options.first.choices.first.groupName, 'Recommended');
      expect(options.first.accepts('model-smart'), isTrue);
      expect(options.first.accepts('not-an-option'), isFalse);
      expect(options.last.isBoolean, isTrue);
      expect(options.last.currentLabel, 'On');
      expect(options.last.accepts(false), isTrue);
      expect(options.last.accepts('true'), isFalse);
    });

    test('ignores malformed and unsupported ACP options', () {
      final options = AIAgentSessionConfigOption.parseList([
        {
          'id': 'unknown',
          'name': 'Unknown',
          'type': 'slider',
          'currentValue': 5,
        },
        {
          'id': 'invalid_select',
          'name': 'Invalid',
          'type': 'select',
          'currentValue': 'missing',
          'options': [
            {'value': 'available', 'name': 'Available'},
          ],
        },
        {
          'id': 'invalid_boolean',
          'name': 'Invalid bool',
          'type': 'boolean',
          'currentValue': 'yes',
        },
        {'id': 'too_long'},
      ]);

      expect(options, isEmpty);
      expect(
        AIAgentSessionConfigOption.parseList(
          List<Object?>.filled(33, <String, Object?>{}),
        ),
        isEmpty,
      );
    });
  });
}
