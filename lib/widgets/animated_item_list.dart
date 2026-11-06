import 'dart:async';

import 'package:flutter/material.dart';

import 'motion.dart';

/// One row of an [AnimatedItemList], identified by a stable [id].
class AnimatedItem {
  const AnimatedItem(this.id, this.child);

  final Object id;
  final Widget child;
}

/// A lazily built scrolling list that animates changes:
/// * rows that appear fade and slide in (the first screenful staggers in
///   when the list first loads);
/// * rows that disappear (e.g. a deleted delivery) fade out and collapse.
///
/// Just pass the new [items] each time the data reloads; the widget works out
/// what was added and removed from the item ids.
class AnimatedItemList extends StatefulWidget {
  const AnimatedItemList({
    super.key,
    required this.items,
    this.padding,
  });

  final List<AnimatedItem> items;
  final EdgeInsetsGeometry? padding;

  @override
  State<AnimatedItemList> createState() => _AnimatedItemListState();
}

class _Entry {
  _Entry(this.item, {this.enterDelay});

  AnimatedItem item;

  /// Non-null while the row still has to play its entrance.
  Duration? enterDelay;
  bool removing = false;
}

class _AnimatedItemListState extends State<AnimatedItemList> {
  static const _initialStaggerCount = 12;
  static const _stagger = Duration(milliseconds: 40);

  late List<_Entry> _entries;
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    _entries = [
      for (var i = 0; i < widget.items.length; i++)
        _Entry(widget.items[i],
            enterDelay: i < _initialStaggerCount ? _stagger * i : null),
    ];
    _clearEntrancesLater();
  }

  @override
  void didUpdateWidget(AnimatedItemList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.items, widget.items)) return;

    final newIds = {for (final item in widget.items) item.id};
    final oldById = {for (final e in _entries) e.item.id: e};
    final merged = <_Entry>[];
    var next = 0;

    _Entry entryFor(AnimatedItem item) {
      final existing = oldById[item.id];
      if (existing != null && !existing.removing) {
        return existing..item = item;
      }
      return _Entry(item, enterDelay: Duration.zero);
    }

    // Keep removed rows in their old position so they can collapse in place.
    for (final old in _entries) {
      if (newIds.contains(old.item.id)) {
        while (next < widget.items.length) {
          final item = widget.items[next++];
          merged.add(entryFor(item));
          if (item.id == old.item.id) break;
        }
      } else {
        merged.add(old..removing = true);
      }
    }
    while (next < widget.items.length) {
      merged.add(entryFor(widget.items[next++]));
    }
    _entries = merged;

    if (_entries.any((e) => e.removing)) {
      _timers.add(Timer(Motion.medium + const Duration(milliseconds: 50), () {
        if (!mounted) return;
        setState(() => _entries.removeWhere((e) => e.removing));
      }));
    }
    _clearEntrancesLater();
  }

  /// Once entrances have played, rows built later (scrolled into view)
  /// appear without animating.
  void _clearEntrancesLater() {
    _timers.add(Timer(Motion.long + _stagger * _initialStaggerCount, () {
      for (final e in _entries) {
        e.enterDelay = null;
      }
    }));
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return ListView.builder(
      padding: widget.padding,
      itemCount: _entries.length,
      findChildIndexCallback: (key) {
        final id = (key as ValueKey<Object>).value;
        final index = _entries.indexWhere((e) => e.item.id == id);
        return index < 0 ? null : index;
      },
      itemBuilder: (context, index) {
        final entry = _entries[index];
        return _AnimatedRow(
          key: ValueKey<Object>(entry.item.id),
          enterDelay: reduced ? null : entry.enterDelay,
          removing: entry.removing,
          animate: !reduced,
          child: entry.item.child,
        );
      },
    );
  }
}

class _AnimatedRow extends StatefulWidget {
  const _AnimatedRow({
    super.key,
    required this.enterDelay,
    required this.removing,
    required this.animate,
    required this.child,
  });

  final Duration? enterDelay;
  final bool removing;
  final bool animate;
  final Widget child;

  @override
  State<_AnimatedRow> createState() => _AnimatedRowState();
}

class _AnimatedRowState extends State<_AnimatedRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: Motion.medium);
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final Animation<Offset> _slide =
      Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(_curve);
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    final delay = widget.enterDelay;
    if (widget.removing || !widget.animate) {
      _controller.value = widget.removing ? 0 : 1;
    } else if (delay == null) {
      _controller.value = 1;
    } else if (delay == Duration.zero) {
      _controller.forward();
    } else {
      _delay = Timer(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void didUpdateWidget(_AnimatedRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.removing && !oldWidget.removing) {
      _delay?.cancel();
      if (widget.animate) {
        _controller.reverse();
      } else {
        _controller.value = 0;
      }
    } else if (!widget.removing && oldWidget.removing) {
      // The row came back (e.g. restored) before it finished collapsing.
      if (widget.animate) {
        _controller.forward();
      } else {
        _controller.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: widget.removing,
      child: SizeTransition(
        sizeFactor: _curve,
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: _curve,
          child: SlideTransition(position: _slide, child: widget.child),
        ),
      ),
    );
  }
}
