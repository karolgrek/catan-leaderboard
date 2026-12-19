import 'package:cloud_firestore/cloud_firestore.dart';

class GroupModel {
  final String id;
  final String name;
  final String createdBy;
  final List<String> members;
  final DateTime createdAt;
  final String inviteCode;
  final bool hasPersistedInviteCode;

  GroupModel({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.members,
    required this.createdAt,
    String? inviteCode,
    this.hasPersistedInviteCode = true,
  }) : inviteCode = (inviteCode != null && inviteCode.isNotEmpty)
            ? inviteCode
            : fallbackSixDigitCode(id);

  static String fallbackSixDigitCode(String groupId) {
    int hash = 2166136261;
    for (int i = 0; i < groupId.length; i++) {
      hash ^= groupId.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7fffffff;
    }
    final int code = 100000 + (hash % 900000);
    return code.toString();
  }

  factory GroupModel.fromMap(Map<String, dynamic> data, String id) {
    final String? rawCode = data['inviteCode'] as String?;
    final bool persisted = rawCode != null && rawCode.trim().isNotEmpty;
    return GroupModel(
      id: id,
      name: data['name'] ?? '',
      createdBy: data['createdBy'] ?? '',
      members: List<String>.from(data['members'] ?? []),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      inviteCode: persisted ? rawCode.trim() : fallbackSixDigitCode(id),
      hasPersistedInviteCode: persisted,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'createdBy': createdBy,
      'members': members,
      'createdAt': Timestamp.fromDate(createdAt),
      'inviteCode': inviteCode,
    };
  }
}
