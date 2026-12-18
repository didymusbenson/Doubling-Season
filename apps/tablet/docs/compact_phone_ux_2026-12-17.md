# Compact single-player phone follow-up

This pass follows the **user-edited** Compact iPhone Fixes deck. Preserve the
amount of useful content visible at default type, without reducing type or hit
targets. Reflow only where width or accessibility text actually requires it.
Do not redesign the expanded token card or the Damage & Counters entry.

- History and Undo qualify duplicate affected player names by seat while keeping
  the existing actions and using the saved event’s scope.
- Rules pins Close in the existing heading slot. The modifier rows scroll below
  it. New Game keeps its two inline actions at standard type and reflows only
  when larger text needs it. The reset and archive behavior is unchanged.
- Put Custom token beside search and retain all four tabs on one row. The empty
  Favorites guidance is distinct from a query with no matches.
- Add Counter keeps an editable exact amount with adjacent decrement and
  increment controls, one row of five presets, and one explicit Back action.
- Keep the artwork preview geometry and expose its original Close button by
  name. In the editor, group metadata and printing beside the existing art,
  then keep the art presentation choices in one row and place Remove last.
- Keep Saved Setups on the same form row and trade save-button width for name
  field width. Destructive confirmations keep the same scope and use a
  destructive style on phones.
- Startup Retry takes priority over sanitized details. The compact recovery
  banner keeps a usable board open; preservation text requires verified
  retention, and storage schema, archive and transaction boundaries are
  unchanged.

## Evidence

- Base iPhone 17 simulator, iOS 26.2, 402 × 874 logical points: the same six
  full Rules rows through Chatterfang before scrolling. At the sampled
  column, all six stepper fills had identical pixel intervals before and
  after. Native automation opened and scrolled Rules and used the explicitly
  named Close action. New Game had both actions present at standard type.
- Native phone captured the inline token search and its Favorites empty state.
  With the real keyboard open, a no-match query appeared and Custom token
  stayed visible. Widget coverage exercises the 320 × 568 layout, keyboard
  insets, five same-row presets, exact amounts above five and Back/Close.
- Native recovery automation exercised Retry and sanitized details using
  synthetic unreadable and recoverable saves. Repository tests verify the
  original damaged bytes remain recoverable. No production saves were used.
- iPad simulator: identical rendered pixels for baseline and updated
  four- and six-seat test boards in portrait. Adaptive/drawer widget tests
  cover short landscape and four through six seats as well.
- No physical-device install, VoiceOver session or external deployment
  was performed.
