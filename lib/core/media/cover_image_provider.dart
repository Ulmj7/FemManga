import 'package:flutter/painting.dart';

/// Cover contracts accept bundled artwork and catalog URLs alike.
ImageProvider<Object> coverImageProvider(String path) =>
    path.startsWith('https://') || path.startsWith('http://')
    ? NetworkImage(path)
    : AssetImage(path);
