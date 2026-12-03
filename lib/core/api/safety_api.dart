import 'api_client.dart';

/// What a report is about. Matches the backend's `ReportTargetType`.
enum ReportTarget { user, item, listing, message }

/// Why something is reported. Matches the backend's `ReportReason`.
enum ReportReason {
  spam('Spam', 'Unwanted ads, repeated posts or junk messages'),
  harassment('Harassment or bullying', 'Threats, insults or abuse aimed at someone'),
  inappropriate('Inappropriate content', 'Offensive, sexual or violent pictures or words'),
  scam('Scam or fraud', 'Asking for payment off the app, fake deals'),
  counterfeit('Fake or counterfeit', 'A chip that isn’t what it claims to be'),
  other('Something else', 'Tell us what’s wrong');

  const ReportReason(this.label, this.hint);

  final String label;
  final String hint;
}

/// Reporting and blocking, required by the App Store (Guideline 1.2) and
/// Google Play (User Generated Content policy). See the backend's
/// API-REFERENCE.md, "report & block".
class SafetyApi {
  SafetyApi(this.client);

  final ApiClient client;

  Future<void> report({
    required ReportTarget target,
    required int targetId,
    required ReportReason reason,
    String? details,
  }) => client.post(
    '/api/reports',
    body: {
      'targetType': target.name.toUpperCase(),
      'targetId': targetId,
      'reason': reason.name.toUpperCase(),
      if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
    },
  );

  Future<void> block(int userId) => client.post('/api/blocks/$userId');

  Future<void> unblock(int userId) => client.delete('/api/blocks/$userId');

  /// The people this account has blocked, newest first.
  Future<List<BlockedUser>> blocked() async {
    final data = await client.get('/api/blocks') as List<dynamic>;
    return [for (final row in data) BlockedUser.fromJson(row as Map<String, dynamic>)];
  }
}

class BlockedUser {
  const BlockedUser({required this.id, required this.name, this.avatarUrl});

  factory BlockedUser.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    final fullName = user['fullName'] as String?;
    return BlockedUser(
      id: user['id'] as int,
      name: (fullName != null && fullName.trim().isNotEmpty) ? fullName : (user['username'] as String? ?? 'Collector'),
      avatarUrl: user['avatarUrl'] as String?,
    );
  }

  final int id;
  final String name;
  final String? avatarUrl;
}
