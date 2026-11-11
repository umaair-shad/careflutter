/// Generic paginated envelope returned by the list endpoints
/// (`{ items, page, limit, total }`), ported from `Paginated<T>` in
/// `carenative/src/api/types/core.ts`.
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
        items: ((j['items'] as List?) ?? const [])
            .map((e) => item(e as Map<String, dynamic>))
            .toList(growable: false),
        page: (j['page'] as num?)?.toInt() ?? 0,
        limit: (j['limit'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
      );
}
