import 'package:bab8/models/card_bridge_model.dart';
import 'package:dio/dio.dart';

class CardApiService {
  final dio = Dio();
  final cardBridgeUrl = "http://localhost:55000"; // SESUAIKAN DENGAN IP PC DAN **PORT** YANG DIGUNAKAN PADA BAB 6

  Future<CardBridgeModel> getUid() async {
    final response = await dio.get("$cardBridgeUrl/cards");
    return CardBridgeModel.fromJson(response.data);
  }

  Future deleteCard({required String idCard}) async =>
      (await dio.delete("$cardBridgeUrl/card/delete/$idCard")).data;
}
