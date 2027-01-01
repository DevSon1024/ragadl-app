import 'package:html/parser.dart' as html show parse;
import '../models/latest_item.dart';

class LatestParser {
  static const String baseUrl = 'https://www.ragalahari.com';

  static List<LatestItem> parseHtml(String htmlString) {
    final document = html.parse(htmlString);
    final columns = document.getElementsByClassName('column');
    final baseUri = Uri.parse(baseUrl);

    final tempList = <LatestItem>[];

    for (final col in columns) {
      final aTag = col.querySelector('a.galimg');
      final imgTag = aTag?.querySelector('img');
      final h5Tag = col.querySelector('h5.galleryname a.galleryname');
      final h6Tag = col.querySelector('h6.gallerydate');

      final rawImgSrc = (imgTag?.attributes['data-src'] ??
              imgTag?.attributes['data-original'] ??
              imgTag?.attributes['src'] ??
              '')
          .trim();
      if (rawImgSrc.isEmpty ||
          !rawImgSrc.toLowerCase().endsWith('thumb.jpg')) {
        continue;
      }

      final imgSrc = baseUri.resolve(rawImgSrc).toString();
      final partialUrl = aTag?.attributes['href']?.trim() ?? '';
      if (partialUrl.isEmpty) continue;
      final fullUrl = baseUri.resolve(partialUrl).toString();

      final galleryTitle =
          h5Tag?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
      final galleryDate =
          h6Tag?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';

      tempList.add(LatestItem(
        url: fullUrl,
        image: imgSrc,
        title: galleryTitle,
        date: galleryDate,
        name: '',
        profileLink: '',
      ));
    }

    return tempList;
  }
}
