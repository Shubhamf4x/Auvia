import 'dart:io';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/scope.dart';

class UserAvatar extends StatelessWidget {
  final double size;
  const UserAvatar({super.key, required this.size});

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) {
      final letter = Center(
        child: Text(
          state.userName.isEmpty
              ? 'A'
              : state.userName.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: AppText.pageTitle.copyWith(
            fontSize: size * 0.36,
            color: Colors.white,
          ),
        ),
      );
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: AppColors.aiGradient,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border, width: 2),
        ),
        child: ClipOval(
          child: switch (state.avatarPath) {
            null => letter,
            final path => Image.file(
              File(path),
              cacheWidth: 200,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => letter,
            ),
          },
        ),
      );
    },
  );
}
