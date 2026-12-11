import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/plugins/gf_stylophone_plugin.dart';

/// The pattern handed to the native arpeggio for each chord choice.
void main() {
  test('Held notes starts as a lone note, not the last preset', () {
    // Reopening a project saved on Held notes used to push the Fifth
    // ([0, 7]): one key then played an arpeggio.
    expect(
      GFStyloPhonePlugin.chipArpPatternFor(
        GFStyloPhonePlugin.chipArpCustomIndex,
      ),
      [0],
    );
  });

  test('the presets keep their intervals', () {
    expect(GFStyloPhonePlugin.chipArpPatternFor(1), [0, 4, 7]);
    expect(GFStyloPhonePlugin.chipArpPatternFor(8), [0, 7]);
  });
}
