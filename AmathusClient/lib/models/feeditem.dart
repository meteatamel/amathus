import 'package:amathus/models/feed.dart';
import 'package:amathus/utils/constants.dart' as Constants;
import 'package:json_annotation/json_annotation.dart';

part 'feeditem.g.dart';

@JsonSerializable()
class FeedItem {
  @JsonKey(name: 'Title')
  final String title;

  @JsonKey(name: 'PublishDate')
  final DateTime publishDate;

  @JsonKey(name: 'Summary')
  final String? summary;

  @JsonKey(name: 'Detail')
  final String? detail;

  @JsonKey(name: 'ImageUrl')
  final String? imageUrl;

  @JsonKey(name: 'Url')
  final String? url;

  @JsonKey(name: 'Author')
  final String? author;

  @JsonKey(name: 'IsColumnist')
  final bool isColumnist;

  @JsonKey(name: 'Topic')
  final String? topic;

  @JsonKey(includeFromJson: false, includeToJson: false)
  Feed? feed;

  @JsonKey(includeFromJson: false, includeToJson: false)
  String? _cachedEffectiveTopic;

  FeedItem(
    this.title,
    this.publishDate,
    this.summary,
    this.detail,
    this.imageUrl,
    this.url, {
    this.author,
    this.isColumnist = false,
    this.topic,
  });

  String get effectiveTopic => _cachedEffectiveTopic ??= Constants.resolveTopic(
        topic,
        title: title,
        summary: summary,
        detail: detail,
        url: url,
      );

  factory FeedItem.fromJson(Map<String, dynamic> json) =>
      _$FeedItemFromJson(json);

  Map<String, dynamic> toJson() => _$FeedItemToJson(this);
}