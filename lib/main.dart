import 'package:flutter/material.dart';

void main() {
  runApp(const TripplyApp());
}

class TripplyApp extends StatelessWidget {
  const TripplyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tripply',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tripply')),
      body: const Center(child: Text('Tus recuerdos de viaje')),
    );
  }
}
