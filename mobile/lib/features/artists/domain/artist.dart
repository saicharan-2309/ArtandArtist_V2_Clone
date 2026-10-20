class Artist {
  const Artist({
    required this.id,
    required this.profileId,
    required this.displayName,
    this.bio,
    this.city,
    this.disciplines = const [],
    this.hourlyRateInr,
  });

  factory Artist.fromJson(Map<String, dynamic> json) => Artist(
    id: json['id'] as String,
    profileId: json['profile_id'] as String,
    displayName: json['display_name'] as String,
    bio: json['bio'] as String?,
    city: json['city'] as String?,
    disciplines: (json['disciplines'] as List<dynamic>? ?? const [])
        .cast<String>(),
    hourlyRateInr: json['hourly_rate_inr'] as int?,
  );

  final String id;
  final String profileId;
  final String displayName;
  final String? bio;
  final String? city;
  final List<String> disciplines;
  final int? hourlyRateInr;

  Map<String, dynamic> toJson() => {
    'id': id,
    'profile_id': profileId,
    'display_name': displayName,
    'bio': bio,
    'city': city,
    'disciplines': disciplines,
    'hourly_rate_inr': hourlyRateInr,
  };
}
