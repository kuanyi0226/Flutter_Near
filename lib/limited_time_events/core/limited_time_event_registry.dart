import 'package:flutter/material.dart';

import '../campus_exploration/campus_exploration_limited_time_event.dart';
import '../first_brew/first_brew_limited_time_event.dart';
import '../halloween/halloween_limited_time_event.dart';
import 'limited_time_event_config.dart';
import 'limited_time_event_module.dart';

class LimitedTimeEventRegistry {
  const LimitedTimeEventRegistry._();

  static LimitedTimeEventModule buildModule(LimitedTimeEventConfig config) {
    switch (config.type) {
      case 'campus_exploration':
        return CampusExplorationLimitedTimeEvent.fromConfig(config);
      case 'first_brew':
        return FirstBrewLimitedTimeEvent.fromConfig(config);
      case 'halloween':
        return HalloweenLimitedTimeEvent.fromConfig(config);
      default:
        return _GenericLimitedTimeEventModule(config);
    }
  }
}

/// Unknown future types still appear in the generic activity center instead of
/// breaking the whole Remote Config parse. They simply expose no station tool.
class _GenericLimitedTimeEventModule extends LimitedTimeEventModule {
  @override
  final LimitedTimeEventConfig limitedTimeEventConfig;

  _GenericLimitedTimeEventModule(this.limitedTimeEventConfig);

  @override
  Widget buildOverviewPage(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(limitedTimeEventConfig.nameZh)),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(limitedTimeEventConfig.descriptionZh),
      ),
    );
  }
}
