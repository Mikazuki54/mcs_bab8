class ServoStatusModel {
  List<Result> result;

  ServoStatusModel({required this.result});

  factory ServoStatusModel.fromJson(Map<String, dynamic> json) =>
      ServoStatusModel(
        result: [for (final x in json["result"]) Result.fromJson(x)],
      );
}

class Result {
  int id;
  int srvStatus;

  Result({required this.id, required this.srvStatus});

  factory Result.fromJson(Map<String, dynamic> json) =>
      Result(id: json["id"], srvStatus: json["srv_status"]);
}
