import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable state for the AS5 swipeable review deck.
class As5ReviewState {
  const As5ReviewState({this.index = 0, this.submitted = false});

  static const int cardCount = 4;

  final int index;
  final bool submitted;

  As5ReviewState copyWith({int? index, bool? submitted}) => As5ReviewState(
        index: index ?? this.index,
        submitted: submitted ?? this.submitted,
      );
}

class As5ReviewController extends Notifier<As5ReviewState> {
  @override
  As5ReviewState build() => const As5ReviewState();

  void goTo(int index) {
    if (index < 0 || index >= As5ReviewState.cardCount) return;
    state = state.copyWith(index: index);
  }

  void next() {
    if (state.index >= As5ReviewState.cardCount - 1) return;
    state = state.copyWith(index: state.index + 1);
  }

  void previous() {
    if (state.index <= 0) return;
    state = state.copyWith(index: state.index - 1);
  }

  void submit() => state = state.copyWith(submitted: true);

  /// Restores review state to clean initial values.
  void reset() => state = const As5ReviewState();
}

final as5ReviewProvider =
    NotifierProvider<As5ReviewController, As5ReviewState>(As5ReviewController.new);
