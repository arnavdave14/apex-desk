import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Test Stack IntrinsicHeight All Positioned', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  height: 400,
                  color: Colors.red,
                ),
              ),
              Expanded(
                child: Container(
                  padding: EdgeInsets.all(28),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0, left: 0, right: 0, height: 40,
                        child: Text('Header'),
                      ),
                      Positioned(
                        top: 50, left: 0, right: 0, bottom: 0,
                        child: ListView(
                          children: [Text('Item')],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    expect(find.text('Item'), findsOneWidget);
  });
}
