import 'package:flutter/material.dart';
import 'latest_page.dart';

class ActressPage extends StatelessWidget {
  final bool showAppBar;

  const ActressPage({super.key, this.showAppBar = true});

  @override
  Widget build(BuildContext context) {
    return LatestPage(
      title: 'Latest Actresses',
      endpointUrl: 'https://www.ragalahari.com/actress/starzone.aspx',
      sectionTitle: 'All Updates',
      showAppBar: showAppBar,
    );
  }
}
