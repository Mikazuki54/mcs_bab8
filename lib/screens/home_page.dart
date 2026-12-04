import 'package:bab8/provider/app_provider.dart';
import 'package:bab8/widget/custom_servo_button.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Stream dibuat sekali saja, bukan di setiap build.
  late final appProvider = context.read<AppProvider>();
  late final servoStream = appProvider.getServoStatus();
  late final uidStream = appProvider.getUid();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Flutter Servo & Cards Control',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xff0B192C),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const SizedBox(height: 50),
          CustomServoButton(
            textLeftButton: appProvider.textLeftButton,
            textRightButton: appProvider.textRightButton,
            colorLeftButton: appProvider.colorLeftButton,
            colorRightButton: appProvider.colorRightButton,
            onTapLeftButton: () => appProvider.changeServoStatus(status: "0"),
            onTapRightButton: () => appProvider.changeServoStatus(status: "1"),
          ),
          const SizedBox(height: 30),
          StreamBuilder(
            stream: servoStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(
                  "[ERROR]: Failed to get servo status: ${snapshot.error}",
                );
              }
              if (!snapshot.hasData) return const CircularProgressIndicator();
              final servo = snapshot.data!.result;
              if (servo.isEmpty) return const Text("Servo status: no data");
              return Text(
                "Servo Status: ${servo.first.srvStatus}",
                style: const TextStyle(fontSize: 20),
              );
            },
          ),
          const SizedBox(height: 40),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(width: 3, color: Colors.black)),
              borderRadius: BorderRadius.vertical(top: Radius.circular(40)),
            ),
            child: const Column(
              children: [SizedBox(height: 30), Text("Card ID Register:")],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: uidStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text("[ERROR]: Connection Error. Failed to get ID"),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final cards = snapshot.data!.result;
                if (cards.isEmpty) {
                  return const Center(child: Text("Belum ada kartu terdaftar"));
                }
                return ListView.builder(
                  itemCount: cards.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 40,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(cards[index].id),
                        IconButton(
                          icon: const Icon(Icons.delete),
                          tooltip: "Hapus kartu",
                          onPressed: () =>
                              appProvider.deleteUid(uid: cards[index].id),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
