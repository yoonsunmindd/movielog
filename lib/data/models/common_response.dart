/// 워크북 서버의 공용 응답 포맷. result가 null이면 fromJsonT를 호출하지 않는다.
class CommonResponse<T> {
  final bool isSuccess;
  final String code;
  final String message;
  final T? result;

  const CommonResponse({
    required this.isSuccess,
    required this.code,
    required this.message,
    this.result,
  });

  /// result가 객체(Map)일 수도, 배열(List)일 수도 있어서(즐겨찾기 목록 등)
  /// fromJsonT에는 원본 그대로 넘기고 호출부가 알맞게 캐스팅한다.
  factory CommonResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object?) fromJsonT,
  ) {
    final rawResult = json['result'];
    return CommonResponse<T>(
      isSuccess: json['isSuccess'] as bool,
      code: json['code'] as String,
      message: json['message'] as String,
      result: rawResult == null ? null : fromJsonT(rawResult),
    );
  }
}
