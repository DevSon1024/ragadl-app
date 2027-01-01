import 'package:discovery_api/discovery_api.dart';
import 'package:html/parser.dart' as html_parser;

import '../../features/gallery_links/logic/parsers/site_parser.dart';

/// Stateless, isolate-safe [DiscoveryGalleryParser] backed by the core [ParserFactory].
class HostGalleryParser extends DiscoveryGalleryParser {
  const HostGalleryParser();

  @override
  List<String> extractGalleryLinks(String html, String profileUrl) {
    final document = html_parser.parse(html);
    final parser = ParserFactory.getParser(profileUrl);
    return parser.extractGalleryLinks(document, profileUrl);
  }

  @override
  List<DiscoveryGalleryPreview> extractProfileGalleryPreviews(
    String html,
    String profileUrl,
  ) {
    final document = html_parser.parse(html);
    final parser = ParserFactory.getParser(profileUrl);
    if (parser is RagalahariParser) {
      return parser.extractProfileGalleryPreviews(document, profileUrl);
    }
    return parser
        .extractGalleryLinks(document, profileUrl)
        .map((url) => DiscoveryGalleryPreview(url: url))
        .toList();
  }

  @override
  DiscoveryGalleryMetadata extractGalleryMetadata(String html, String link) {
    final document = html_parser.parse(html);
    final parser = ParserFactory.getParser(link);
    return DiscoveryGalleryMetadata(
      title: parser.extractTitle(document, link),
      thumbnailUrl: parser.extractThumbnail(document, link),
      pages: parser.getPages(document),
      date: parser.getDate(document),
    );
  }
}
