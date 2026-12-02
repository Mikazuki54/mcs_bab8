import 'package:bab8/models/servo_status_model.dart';
import 'package:dio/dio.dart';

class ServoApiService {
  final dio = Dio();
  final servoControllerUrl = "http://localhost:50001"; // SESUAIKAN DENGAN IP PC DAN **PORT** YANG DIGUNAKAN PADA BAB 7

  Future<ServoStatusModel> getServoStatus() async {
    final response = await dio.get("$servoControllerUrl/servo/status");
    return ServoStatusModel.fromJson(response.data);
  }

  Future writeServoStatus({required String status}) async =>
      (await dio.put("$servoControllerUrl/servo/update/$status")).data;
}
