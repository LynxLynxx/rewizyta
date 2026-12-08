import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// Starts [cubit] at [initial] and returns the sink for its next states.
/// Synchronous, so one `pump` draws an added state.
StreamController<S> emitStates<S>(BlocBase<S> cubit, S initial) {
  final states = StreamController<S>.broadcast(sync: true);
  addTearDown(states.close);
  whenListen(cubit, states.stream, initialState: initial);
  return states;
}
