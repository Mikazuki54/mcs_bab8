class CardBridgeModel {
  List<Result> result;

  CardBridgeModel({required this.result});

  factory CardBridgeModel.fromJson(Map<String, dynamic> json) =>
      CardBridgeModel(
        result: [for (final x in json["result"]) Result.fromJson(x)],
      );
}

class Result {
  String id;

  Result({required this.id});

  factory Result.fromJson(Map<String, dynamic> json) => Result(id: json["id"]);
}
