import 'package:flutter/material.dart';
import 'latest_page.dart';

class LatestCelebrityPage extends StatelessWidget {
  final bool showAppBar;

  const LatestCelebrityPage({super.key, this.showAppBar = true});

  @override
  Widget build(BuildContext context) {
    return LatestPage(
      title: 'Latest Celebrities',
      endpointUrl: 'https://www.ragalahari.com/starzone.aspx',
      sectionTitle: 'All Updates',
      showAppBar: showAppBar,
    );
  }
}
