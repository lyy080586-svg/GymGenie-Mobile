import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    required this.name,
    required this.radius,
    this.imageUrl,
    this.backgroundColor,
    this.foregroundColor,
    super.key,
  });

  final String name;
  final double radius;
  final String? imageUrl;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    if (url == null || url.isEmpty) return _fallback();

    return SizedBox.square(
      dimension: radius * 2,
      child: CachedNetworkImage(
        imageUrl: url,
        imageBuilder: (context, imageProvider) => CircleAvatar(
          radius: radius,
          backgroundColor: backgroundColor,
          backgroundImage: imageProvider,
        ),
        placeholder: (context, url) => _fallback(),
        errorWidget: (context, url, error) => _fallback(),
      ),
    );
  }

  Widget _fallback() => CircleAvatar(
        radius: radius,
        backgroundColor: backgroundColor,
        child: Text(
          _initials(name),
          style: TextStyle(color: foregroundColor),
        ),
      );

  String _initials(String value) {
    final parts =
        value.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    if (parts.isEmpty) return '?';
    return parts.take(2).map((part) => part.characters.first).join();
  }
}
