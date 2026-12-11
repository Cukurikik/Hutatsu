import 'package:equatable/equatable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

enum RoomRole { none, host, client }

class RoomState extends Equatable {
  const RoomState({
    required this.code, required this.hostId, required this.hostName,
    required this.hostAvatar, required this.sourceId, required this.sourceLabel,
    required this.showUrl, required this.showTitle, required this.cover,
    required this.episodeId, required this.episodeNumber, required this.episodeUrl,
    required this.category, required this.malId, required this.tmdbId,
    required this.positionMs, required this.playing, required this.rate,
    required this.updatedAt, required this.status,
    this.mode = 'lobby',
  });

  final String code, hostId, hostName, hostAvatar, sourceId, sourceLabel;
  final ShowUrl showUrl, showTitle, cover, episodeId, episodeUrl, category, status;
  final String mode;
  final double? episodeNumber;
  final MalId? malId, tmdbId;
  final int positionMs, updatedAt;
  final bool playing;
  final double rate;

  Map<String, dynamic> toMap() => {
        'code': code, 'hostId': hostId, 'hostName': hostName,
        'hostAvatar': hostAvatar, 'sourceId': sourceId, 'sourceLabel': sourceLabel,
        'showUrl': showUrl, 'showTitle': showTitle, 'cover': cover,
        'episodeId': episodeId, 'episodeNumber': episodeNumber, 'episodeUrl': episodeUrl,
        'category': category, 'malId': malId, 'tmdbId': tmdbId,
        'positionMs': positionMs, 'playing': playing, 'rate': rate,
        'updatedAt': updatedAt, 'status': status, 'mode': mode,
      };

  static RoomState fromMap(Map m) => RoomState(
        code: '${m['code'] ?? m['\$id'] ?? ''}',
        hostId: '${m['hostId'] ?? ''}', hostName: '${m['hostName'] ?? ''}',
        hostAvatar: '${m['hostAvatar'] ?? ''}', sourceId: '${m['sourceId'] ?? ''}',
        sourceLabel: '${m['sourceLabel'] ?? ''}', showUrl: ShowUrl('${m['showUrl'] ?? ''}'),
        showTitle: ShowUrl('${m['showTitle'] ?? ''}'), cover: ShowUrl('${m['cover'] ?? ''}'),
        episodeId: ShowUrl('${m['episodeId'] ?? ''}'),
        episodeNumber: (m['episodeNumber'] as num?)?.toDouble(),
        episodeUrl: ShowUrl('${m['episodeUrl'] ?? ''}'), category: ShowUrl('${m['category'] ?? 'sub'}'),
        malId: MalId.fromNullable((m['malId'] as num?)?.toInt()), tmdbId: MalId.fromNullable((m['tmdbId'] as num?)?.toInt()),
        positionMs: (m['positionMs'] as num?)?.toInt() ?? 0,
        playing: m['playing'] == true, rate: (m['rate'] as num?)?.toDouble() ?? 1.0,
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
        status: ShowUrl('${m['status'] ?? 'active'}'),
        mode: '${m['mode'] ?? 'lobby'}',
      );

  RoomState copyWith({
    int? positionMs, bool? playing, double? rate, int? updatedAt, String? status,
    HostId? hostId, String? hostName, ImageUrl? hostAvatar, EpisodeId? episodeId,
    double? episodeNumber, EpisodeUrl? episodeUrl, String? mode,
  }) =>
      RoomState(
        code: code, hostId: hostId ?? this.hostId, hostName: hostName ?? this.hostName,
        hostAvatar: hostAvatar ?? this.hostAvatar, sourceId: sourceId,
        sourceLabel: sourceLabel, showUrl: showUrl, showTitle: showTitle, cover: cover,
        episodeId: ShowUrl(episodeId ?? this.episodeId),
        episodeNumber: episodeNumber ?? this.episodeNumber,
        episodeUrl: ShowUrl(episodeUrl ?? this.episodeUrl), category: category,
        malId: malId, tmdbId: tmdbId, positionMs: positionMs ?? this.positionMs,
        playing: playing ?? this.playing, rate: rate ?? this.rate,
        updatedAt: updatedAt ?? this.updatedAt, status: ShowUrl(status ?? this.status),
        mode: mode ?? this.mode,
      );

  @override
  List<Object?> get props => [code, hostId, hostName, hostAvatar, sourceId,
        sourceLabel, showUrl, showTitle, cover, episodeId, episodeNumber,
        episodeUrl, category, malId, tmdbId, positionMs, playing, rate, updatedAt, status, mode];
}

class RoomParticipant extends Equatable {
  const RoomParticipant({required this.userId, required this.name,
    required this.avatar, required this.state, required this.joinedAt,
    required this.lastSeenAt, this.wantsControl = false});
  final UserId userId, name, avatar, state;
  final int joinedAt, lastSeenAt;
  final bool wantsControl;
  Map<String, dynamic> toMap() => {'userId': userId, 'name': name,
        'avatar': avatar, 'state': state, 'joinedAt': joinedAt,
        'lastSeenAt': lastSeenAt, 'wantsControl': wantsControl};
  static RoomParticipant fromMap(Map m) => RoomParticipant(
        userId: UserId('${m['userId'] ?? ''}'), name: UserId('${m['name'] ?? ''}'),
        avatar: UserId('${m['avatar'] ?? ''}'), state: UserId('${m['state'] ?? 'watching'}'),
        joinedAt: (m['joinedAt'] as num?)?.toInt() ?? 0,
        lastSeenAt: (m['lastSeenAt'] as num?)?.toInt() ?? 0,
        wantsControl: m['wantsControl'] == true);
  RoomParticipant copyWith({String? state, int? lastSeenAt, bool? wantsControl}) =>
      RoomParticipant(
        userId: userId, name: name, avatar: avatar, state: UserId(state ?? this.state),
        joinedAt: joinedAt, lastSeenAt: lastSeenAt ?? this.lastSeenAt,
        wantsControl: wantsControl ?? this.wantsControl);
  @override
  List<Object?> get props => [userId, name, avatar, state, joinedAt, lastSeenAt, wantsControl];
}

class RoomMessage extends Equatable {
  const RoomMessage({required this.userId, required this.name,
    required this.avatar, required this.text, required this.createdAt});
  final UserId userId, name, avatar, text;
  final int createdAt;
  Map<String, dynamic> toMap() => {'userId': userId, 'name': name,
        'avatar': avatar, 'text': text, 'createdAt': createdAt};
  static RoomMessage fromMap(Map m) => RoomMessage(
        userId: UserId('${m['userId'] ?? ''}'), name: UserId('${m['name'] ?? ''}'),
        avatar: UserId('${m['avatar'] ?? ''}'), text: UserId('${m['text'] ?? ''}'),
        createdAt: (m['createdAt'] as num?)?.toInt() ?? 0);
  @override
  List<Object?> get props => [userId, name, avatar, text, createdAt];
}
