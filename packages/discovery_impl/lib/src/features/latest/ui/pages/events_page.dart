import 'package:flutter/material.dart';
import 'latest_page.dart';

class LatestEventsPage extends StatelessWidget {
  final bool showAppBar;

  const LatestEventsPage({super.key, this.showAppBar = true});

  @override
  Widget build(BuildContext context) {
    return LatestPage(
      title: 'Latest Functions',
      endpointUrl: 'https://www.ragalahari.com/functions.aspx',
      sectionTitle: 'All Events',
      actionLabel: 'Related Events',
      showActionButton: false,
      showAppBar: showAppBar,
    );
  }
}
