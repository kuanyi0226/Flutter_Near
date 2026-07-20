import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:near/main.dart';

void main() {
  test('Near app entry widget exists', () {
    expect(const NearApp(), isA<StatelessWidget>());
  });
}
