import 'dart:math';
import 'package:flutter/material.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';

class ConnectorRouter {
  static Offset getAnchorPoint(CanvasNode node, AnchorPosition anchor) {
    switch (anchor) {
      case AnchorPosition.top:
        return Offset(node.x + node.width / 2, node.y);
      case AnchorPosition.right:
        return Offset(node.x + node.width, node.y + node.height / 2);
      case AnchorPosition.bottom:
        return Offset(node.x + node.width / 2, node.y + node.height);
      case AnchorPosition.left:
        return Offset(node.x, node.y + node.height / 2);
    }
  }

  static Path routeEdge(
    Offset start,
    AnchorPosition startAnchor,
    Offset end,
    AnchorPosition endAnchor,
    ConnectorRouting routing,
  ) {
    final path = Path();
    path.moveTo(start.dx, start.dy);

    switch (routing) {
      case ConnectorRouting.straight:
        path.lineTo(end.dx, end.dy);
        break;

      case ConnectorRouting.curved:
        final double dx = (end.dx - start.dx).abs() * 0.5;
        final double dy = (end.dy - start.dy).abs() * 0.5;

        Offset cp1 = start;
        Offset cp2 = end;

        if (startAnchor == AnchorPosition.right) {
          cp1 = Offset(start.dx + max(dx, 30), start.dy);
        } else if (startAnchor == AnchorPosition.left) {
          cp1 = Offset(start.dx - max(dx, 30), start.dy);
        } else if (startAnchor == AnchorPosition.bottom) {
          cp1 = Offset(start.dx, start.dy + max(dy, 30));
        } else {
          cp1 = Offset(start.dx, start.dy - max(dy, 30));
        }

        if (endAnchor == AnchorPosition.left) {
          cp2 = Offset(end.dx - max(dx, 30), end.dy);
        } else if (endAnchor == AnchorPosition.right) {
          cp2 = Offset(end.dx + max(dx, 30), end.dy);
        } else if (endAnchor == AnchorPosition.top) {
          cp2 = Offset(end.dx, end.dy - max(dy, 30));
        } else {
          cp2 = Offset(end.dx, end.dy + max(dy, 30));
        }

        path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, end.dx, end.dy);
        break;

      case ConnectorRouting.orthogonal:
        final double midX = (start.dx + end.dx) / 2;
        path.lineTo(midX, start.dy);
        path.lineTo(midX, end.dy);
        path.lineTo(end.dx, end.dy);
        break;
    }

    return path;
  }
}
