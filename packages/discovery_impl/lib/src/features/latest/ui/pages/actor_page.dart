import 'package:flutter/material.dart';
import 'latest_page.dart';

class ActorPage extends StatelessWidget {
  final bool showAppBar;

  const ActorPage({super.key, this.showAppBar = true});

  @override
  Widget build(BuildContext context) {
    return LatestPage(
      title: 'Latest Actors',
      endpointUrl: 'https://www.ragalahari.com/actor/starzone.aspx',
      sectionTitle: 'All Updates',
      showAppBar: showAppBar,
    );
  }
}
