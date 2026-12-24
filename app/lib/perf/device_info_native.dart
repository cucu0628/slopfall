import 'dart:io';

Map<String, Object?> platformDeviceInfo() => {
      'platform': Platform.operatingSystem,
      'osVersion': Platform.operatingSystemVersion,
      'cpuCores': Platform.numberOfProcessors,
      'dartVersion': Platform.version.split(' ').first,
    };
