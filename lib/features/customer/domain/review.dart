/// A customer's rating of a completed visit (`Review` in caregiver.ts).
class Review {
  const Review({
    required this.id,
    required this.visitId,
    required this.customerId,
    required this.caregiverId,
    required this.rating,
    this.comment,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String visitId;
  final String customerId;
  final String caregiverId;
  final int rating; // 1–5
  final String? comment;
  final String createdAt;
  final String updatedAt;

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: j['id'] as String,
        visitId: j['visitId'] as String? ?? '',
        customerId: j['customerId'] as String? ?? '',
        caregiverId: j['caregiverId'] as String? ?? '',
        rating: (j['rating'] as num).toInt(),
        comment: j['comment'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// POST `/customer/visits/:id/review` body (`ReviewInput`).
class ReviewInput {
  const ReviewInput({required this.rating, this.comment});

  /// 1–5.
  final int rating;
  final String? comment;

  Map<String, dynamic> toJson() => {
        'rating': rating,
        if (comment != null) 'comment': comment,
      };
}
