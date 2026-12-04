import 'package:bab8/models/card_bridge_model.dart';
import 'package:dio/dio.dart';

class CardApiService {
  final dio = Dio();
  final cardControllerUrl = "http://127.0.0.1:50000";

  Future<CardBridgeModel> getUid() async {
    final response = await dio.get("$cardControllerUrl/cards");
    return CardBridgeModel.fromJson(response.data);
  }
  Future deleteCard({required String idCard}) async => 
      (await dio.delete("$cardControllerUrl/card/delete/$idCard")).data;
}