class SectionModel {
  final int id;
  final String syncUuid;
  final String name;
  final String description;
  final int? parentId;
  final bool acceptsNotes;
  final String icon;
  final int sortOrder;
  final int noteCount;
  final String createdAt;
  final String updatedAt;

  const SectionModel({
    required this.id,
    required this.syncUuid,
    required this.name,
    required this.description,
    this.parentId,
    this.acceptsNotes = true,
    this.icon = '📁',
    this.sortOrder = 0,
    this.noteCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SectionModel.fromMap(Map<String, Object?> m, {int noteCount = 0}) {
    return SectionModel(
      id: (m['id'] as num).toInt(),
      syncUuid: (m['sync_uuid'] as String?) ?? '',
      name: (m['name'] as String?) ?? '',
      description: (m['description'] as String?) ?? '',
      parentId: (m['parent_id'] as num?)?.toInt(),
      acceptsNotes: ((m['accepts_notes'] as num?)?.toInt() ?? 1) != 0,
      icon: (m['icon'] as String?) ?? '📁',
      sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
      noteCount: noteCount,
      createdAt: (m['created_at'] as String?) ?? '',
      updatedAt: (m['updated_at'] as String?) ?? '',
    );
  }
}

class NoteModel {
  final int id;
  final String syncUuid;
  final int? sectionId;
  final String? sectionName;
  final String noteType;
  final String icon;
  final String body;
  final String tags;
  final bool isPinned;
  final String createdAt;
  final String updatedAt;
  final int commentCount;
  final int imageCount;
  final int audioCount;

  const NoteModel({
    required this.id,
    required this.syncUuid,
    this.sectionId,
    this.sectionName,
    this.noteType = 'simple',
    this.icon = '📝',
    required this.body,
    this.tags = '',
    this.isPinned = false,
    required this.createdAt,
    required this.updatedAt,
    this.commentCount = 0,
    this.imageCount = 0,
    this.audioCount = 0,
  });

  String get titleLine {
    final first = body.trim().split('\n').first.trim();
    if (first.length <= 90) return first;
    return '${first.substring(0, 90)}…';
  }

  List<String> get tagList => tags
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  factory NoteModel.fromMap(Map<String, Object?> m) {
    return NoteModel(
      id: (m['id'] as num).toInt(),
      syncUuid: (m['sync_uuid'] as String?) ?? '',
      sectionId: (m['section_id'] as num?)?.toInt(),
      sectionName: m['section_name'] as String?,
      noteType: ((m['note_type'] as String?) ?? 'simple').trim().toLowerCase(),
      icon: (m['icon'] as String?) ?? '📝',
      body: (m['body'] as String?) ?? '',
      tags: (m['tags'] as String?) ?? '',
      isPinned: ((m['is_pinned'] as num?)?.toInt() ?? 0) != 0,
      createdAt: (m['created_at'] as String?) ?? '',
      updatedAt: (m['updated_at'] as String?) ?? '',
      commentCount: (m['comment_count'] as num?)?.toInt() ?? 0,
      imageCount: (m['image_count'] as num?)?.toInt() ?? 0,
      audioCount: (m['audio_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class CommentModel {
  final int id;
  final String syncUuid;
  final int noteId;
  final String icon;
  final String body;
  final String createdAt;
  final String updatedAt;

  const CommentModel({
    required this.id,
    required this.syncUuid,
    required this.noteId,
    this.icon = '💬',
    required this.body,
    required this.createdAt,
    required this.updatedAt,
  });

  factory CommentModel.fromMap(Map<String, Object?> m) {
    return CommentModel(
      id: (m['id'] as num).toInt(),
      syncUuid: (m['sync_uuid'] as String?) ?? '',
      noteId: (m['note_id'] as num).toInt(),
      icon: (m['icon'] as String?) ?? '💬',
      body: (m['body'] as String?) ?? '',
      createdAt: (m['created_at'] as String?) ?? '',
      updatedAt: (m['updated_at'] as String?) ?? '',
    );
  }
}

class NoteImageModel {
  final int id;
  final String syncUuid;
  final int noteId;
  final String filename;
  final String caption;
  final int sortOrder;
  final String createdAt;

  const NoteImageModel({
    required this.id,
    required this.syncUuid,
    required this.noteId,
    required this.filename,
    this.caption = '',
    this.sortOrder = 0,
    required this.createdAt,
  });

  factory NoteImageModel.fromMap(Map<String, Object?> m) {
    return NoteImageModel(
      id: (m['id'] as num).toInt(),
      syncUuid: (m['sync_uuid'] as String?) ?? '',
      noteId: (m['note_id'] as num).toInt(),
      filename: (m['filename'] as String?) ?? '',
      caption: (m['caption'] as String?) ?? '',
      sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
      createdAt: (m['created_at'] as String?) ?? '',
    );
  }
}

class AudioAttachmentModel {
  final int id;
  final String syncUuid;
  final int noteId;
  final int? commentId;
  final String filename;
  final String title;
  final String icon;
  final int durationMs;
  final String createdAt;

  const AudioAttachmentModel({
    required this.id,
    required this.syncUuid,
    required this.noteId,
    this.commentId,
    required this.filename,
    this.title = '',
    this.icon = '',
    this.durationMs = 0,
    required this.createdAt,
  });

  factory AudioAttachmentModel.fromMap(Map<String, Object?> m) {
    return AudioAttachmentModel(
      id: (m['id'] as num).toInt(),
      syncUuid: (m['sync_uuid'] as String?) ?? '',
      noteId: (m['note_id'] as num).toInt(),
      commentId: (m['comment_id'] as num?)?.toInt(),
      filename: (m['filename'] as String?) ?? '',
      title: (m['title'] as String?) ?? '',
      icon: (m['icon'] as String?) ?? '',
      durationMs: (m['duration_ms'] as num?)?.toInt() ?? 0,
      createdAt: (m['created_at'] as String?) ?? '',
    );
  }
}

class FavoriteListModel {
  final int id;
  final String syncUuid;
  final int? parentId;
  final String nodeKind;
  final String name;
  final String icon;
  final String description;
  final int itemCount;

  const FavoriteListModel({
    required this.id,
    required this.syncUuid,
    this.parentId,
    this.nodeKind = 'page',
    required this.name,
    this.icon = '📄',
    this.description = '',
    this.itemCount = 0,
  });

  factory FavoriteListModel.fromMap(Map<String, Object?> m, {int itemCount = 0}) {
    return FavoriteListModel(
      id: (m['id'] as num).toInt(),
      syncUuid: (m['sync_uuid'] as String?) ?? '',
      parentId: (m['parent_id'] as num?)?.toInt(),
      nodeKind: (m['node_kind'] as String?) ?? 'page',
      name: (m['name'] as String?) ?? '',
      icon: (m['icon'] as String?) ?? '📄',
      description: (m['description'] as String?) ?? '',
      itemCount: itemCount,
    );
  }
}

class SyncReportModel {
  final String peerId;
  final String peerName;
  final int sectionsAdded;
  final int sectionsUpdated;
  final int notesAdded;
  final int notesUpdated;
  final int notesDeleted;
  final int commentsAdded;
  final int imagesAdded;
  final int audioAdded;
  final int mediaPulled;
  final int mediaPushed;

  const SyncReportModel({
    this.peerId = '',
    this.peerName = '',
    this.sectionsAdded = 0,
    this.sectionsUpdated = 0,
    this.notesAdded = 0,
    this.notesUpdated = 0,
    this.notesDeleted = 0,
    this.commentsAdded = 0,
    this.imagesAdded = 0,
    this.audioAdded = 0,
    this.mediaPulled = 0,
    this.mediaPushed = 0,
  });

  Map<String, dynamic> toJson() => {
        'peer_id': peerId,
        'peer_name': peerName,
        'sections_added': sectionsAdded,
        'sections_updated': sectionsUpdated,
        'notes_added': notesAdded,
        'notes_updated': notesUpdated,
        'notes_deleted': notesDeleted,
        'comments_added': commentsAdded,
        'images_added': imagesAdded,
        'audio_added': audioAdded,
        'media_pulled': mediaPulled,
        'media_pushed': mediaPushed,
      };
}
