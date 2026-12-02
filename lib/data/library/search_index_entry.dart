import '../models/json_read.dart';
import '../models/media_item.dart';

/// Non-sensitive title metadata needed to rebuild a search result card.
class SearchIndexEntry {
  const SearchIndexEntry({
    required this.id,
    required this.name,
    required this.type,
    this.imageTag,
    this.productionYear,
    this.played = false,
    this.isFavorite = false,
    this.unplayedItemCount = 0,
  });

  factory SearchIndexEntry.fromMediaItem(MediaItem item) {
    return SearchIndexEntry(
      id: item.id,
      name: item.name,
      type: item.type,
      imageTag: item.imageTag,
      productionYear: item.productionYear,
      played: item.userData.played,
      isFavorite: item.userData.isFavorite,
      unplayedItemCount: item.userData.unplayedItemCount,
    );
  }

  factory SearchIndexEntry.fromJson(Map<String, dynamic> json) {
    return SearchIndexEntry(
      id: asStringOr(json['id'], ''),
      name: asStringOr(json['name'], ''),
      type: asStringOr(json['type'], ''),
      imageTag: asString(json['imageTag']),
      productionYear: asIntOrNull(json['productionYear']),
      played: asBool(json['played']),
      isFavorite: asBool(json['isFavorite']),
      unplayedItemCount: asInt(json['unplayedItemCount']),
    );
  }

  final String id;
  final String name;
  final String type;
  final String? imageTag;
  final int? productionYear;
  final bool played;
  final bool isFavorite;
  final int unplayedItemCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'type': type,
    if (imageTag != null) 'imageTag': imageTag,
    if (productionYear != null) 'productionYear': productionYear,
    'played': played,
    'isFavorite': isFavorite,
    'unplayedItemCount': unplayedItemCount,
  };

  MediaItem toMediaItem() {
    return MediaItem(
      id: id,
      name: name,
      type: type,
      imageTag: imageTag,
      productionYear: productionYear,
      userData: UserItemData(
        played: played,
        isFavorite: isFavorite,
        unplayedItemCount: unplayedItemCount,
      ),
    );
  }
}
