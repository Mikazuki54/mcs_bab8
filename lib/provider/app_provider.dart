import 'package:bab8/models/card_bridge_model.dart';
import 'package:bab8/models/servo_status_model.dart';
import 'package:bab8/services/card_api_services.dart';
import 'package:bab8/services/servo_api_services.dart';

import 'package:flutter/material.dart';

class AppProvider extends ChangeNotifier{
  final _servoApi = ServoApiService();
  final _cardApi = CardApiService();
  ServoStatusModel? servoStatusModel;
  CardBridgeModel? cardBridgeModel;
  String textLeftButton = "Set Servo to 0";
  String textRightButton = "Set Servo to 1";
  Color colorLeftButton = const Color(0xffFF6500);
  Color colorRightButton = const Color(0xff1E3E62);

  Stream<ServoStatusModel> getServoStatus() async* {
    while (true) {
      yield servoStatusModel = await _servoApi.getServoStatus();
      await Future.delayed(const Duration(seconds: 1));
    }
  }

  Future changeServoStatus({required String status}) =>
        _servoApi.writeServoStatus(status: status);
  
  Stream<CardBridgeModel> getUid() async* {
    while (true) {
      yield cardBridgeModel = await _cardApi.getUid();
      await Future.delayed(const Duration(seconds: 2));
    }
  }
    Future deleteUid({required String uid}) => _cardApi.deleteCard(idCard: uid);
}