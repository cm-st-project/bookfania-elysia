import 'package:flutter/material.dart';
import 'package:testapp3/components/page_guide.dart';
import 'package:testapp3/util/constants.dart';

class DesignWrapper extends StatelessWidget {
  final Widget wrappedWidget;
  final PageGuide guide;

  const DesignWrapper({
    super.key,
    required this.wrappedWidget,
    required this.guide,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 58,
        centerTitle: false,
        elevation: 0,
        backgroundColor: Constants.appBar,
        foregroundColor: Constants.ink,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        actions: [PageHelpButton(guide)],
        title: const Text(
          "Bookfania",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: Constants.ink,
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Constants.butter, Constants.surfaceAlt],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
        child: wrappedWidget,
      ),
    );
  }
}
