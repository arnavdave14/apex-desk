import 'package:flutter/material.dart';

void main() {
  runApp(MaterialApp(
    home: Scaffold(
      body: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                children: [
                  Text('A'),
                  Text('B'),
                ],
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Text('Header'),
                  Expanded(
                    child: ListView(
                      children: [
                        Text('Item'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  ));
}
