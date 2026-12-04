import 'package:bab8/models/servo_status_model.dart';

import 'package:dio/dio.dart';

class ServoApiService {
  final dio = Dio();
  final servoControllerUrl = "http://127.0.0.1:55000";

  Future<ServoStatusModel> getServoStatus() async {
    final response = await dio.get("$servoControllerUrl/servo/status");
    return ServoStatusModel.fromJson(response.data);
  }
  Future writeServoStatus({required String status}) async => 
      (await dio.put("$servoControllerUrl/servo/update/$status")).data;
}