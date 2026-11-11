/// Generic page wrapper for list endpoints (`Paginated<T>` in the RN types).
class Paginated<T> {
  const Paginated({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<T> items;
  final int page;
  final int limit;
  final int total;

  factory Paginated.fromJson(
    Map<String, dynamic> j,
    T Function(Map<String, dynamic>) item,
  ) =>
      Paginated(
        items: (j['items'] as List<dynamic>)
            .map((e) => item(e as Map<String, dynamic>))
            .toList(),
        page: j['page'] as int,
        limit: j['limit'] as int,
        total: j['total'] as int,
      );
}
