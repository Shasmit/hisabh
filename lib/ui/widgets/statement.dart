import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Page margin, on both the dark header and the canvas below it.
const kGutter = 20.0;

/// Above and below each section's rule.
const kSectionGap = 28.0;

/// From here up there is room for two columns.
const kWideBreakpoint = 560.0;

bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kWideBreakpoint;

/// The width of the column this is laid out in: the page between its gutters,
/// or one half of it inside a two-column layout.
double columnWidth(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_ColumnScope>()?.width ??
    MediaQuery.sizeOf(context).width - 2 * pageGutter(context);

/// Whether words and figures no longer fit beside each other, because the
/// column is narrow or the text setting large. They stack instead.
///
/// [taken] is width already spoken for by an avatar or a menu button.
bool isTight(BuildContext context, {double taken = 0}) =>
    (columnWidth(context) - taken) /
        (MediaQuery.textScalerOf(context).scale(16) / 16) <
    215;

class _ColumnScope extends InheritedWidget {
  const _ColumnScope({required this.width, required super.child});

  final double width;

  @override
  bool updateShouldNotify(_ColumnScope oldWidget) => width != oldWidget.width;
}

const _columnGap = 36.0;

/// Two equal columns that know their own width.
class _TwoColumns extends StatelessWidget {
  const _TwoColumns({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => _ColumnScope(
    width: (columnWidth(context) - _columnGap) / 2,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: _columnGap),
        Expanded(child: second),
      ],
    ),
  );
}

/// The gutter, growing on very wide screens so lines stay readable.
double pageGutter(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width > 1000 ? (width - 960) / 2 : kGutter;
}

/// Large type is already large: past this it only pushes figures off the page.
TextScaler displayScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

/// A page's main action. Lives in the dark header, and follows the reader up
/// into the bar as an icon once the header has scrolled away.
class PageAction {
  const PageAction({
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
}

/// A page laid out like a statement: a full-width dark header carrying the
/// title, the key figures and the main action, and a ruled canvas below.
class StatementPage extends StatefulWidget {
  const StatementPage({
    super.key,
    required this.title,
    required this.children,
    this.showTitle = true,
    this.leadingBar,
    this.bar,
    this.eyebrow,
    this.caption,
    this.subheader,
    this.action,
    this.secondaryActions = const [],
    this.barActions = const [],
    this.header,
  });

  /// Named in the header, and in the bar once the header is out of sight.
  final String title;

  /// Off on the overview, where the spending total leads instead.
  final bool showTitle;

  /// Shown at the left of the bar until the page scrolls — the logo.
  final Widget? leadingBar;

  /// Replaces the bar's title altogether, scrolled or not — the search field.
  final Widget? bar;

  /// Date or context, in the mono face above the title.
  final String? eyebrow;

  /// A short italic line under the title.
  final String? caption;

  /// Sits directly under the title: a month stepper, say.
  final WidgetBuilder? subheader;
  final PageAction? action;
  final List<Widget> secondaryActions;
  final List<Widget> barActions;

  /// Key figures. A builder, because it has to be built *inside* the header's
  /// own dark theme to pick up colours that read on it.
  final WidgetBuilder? header;

  /// The canvas, top to bottom. Built lazily.
  final List<Widget> children;

  @override
  State<StatementPage> createState() => _StatementPageState();
}

class _StatementPageState extends State<StatementPage> {
  final _mastheadKey = GlobalKey();
  double _mastheadHeight = 260;
  bool _titleGone = false;
  bool _actionGone = false;

  bool _onScroll(ScrollMetrics metrics, int depth) {
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    // Only measurable while it is on screen; the last height stands otherwise.
    _mastheadHeight =
        _mastheadKey.currentContext?.size?.height ?? _mastheadHeight;
    final titleGone = metrics.pixels > 72;
    final actionGone = metrics.pixels > _mastheadHeight - 48;
    if (titleGone != _titleGone || actionGone != _actionGone) {
      setState(() {
        _titleGone = titleGone;
        _actionGone = actionGone;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Theme(
          data: AppTheme.masthead,
          child: AppBar(
            title:
                widget.bar ??
                (_titleGone
                    ? Text(widget.title, overflow: TextOverflow.ellipsis)
                    : widget.leadingBar),
            actions: [
              ...widget.barActions,
              if (_actionGone && action != null)
                IconButton(
                  tooltip: action.label,
                  onPressed: action.onPressed,
                  icon: Icon(action.icon),
                ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
      body: CustomPaint(
        painter: const _SeamPainter(),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _onScroll(n.metrics, n.depth),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _onScroll(n.metrics, n.depth),
            child: ListView(
              padding: EdgeInsets.only(
                bottom: 32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Masthead(
                  key: _mastheadKey,
                  title: widget.showTitle ? widget.title : null,
                  eyebrow: widget.eyebrow,
                  caption: widget.caption,
                  subheader: widget.subheader,
                  action: action,
                  secondaryActions: widget.secondaryActions,
                  figures: widget.header,
                ),
                ...widget.children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The dark header itself. Continues the bar above it without a seam.
class Masthead extends StatelessWidget {
  const Masthead({
    super.key,
    this.title,
    this.eyebrow,
    this.caption,
    this.subheader,
    this.action,
    this.secondaryActions = const [],
    this.figures,
  });

  final String? title;
  final String? eyebrow;
  final String? caption;
  final WidgetBuilder? subheader;
  final PageAction? action;
  final List<Widget> secondaryActions;
  final WidgetBuilder? figures;

  @override
  Widget build(BuildContext context) {
    final gutter = pageGutter(context);
    return OnInk(
      child: Builder(
        builder: (context) {
          final lead = _lead(context);
          final figures = this.figures?.call(context);
          final Widget content;
          if (figures == null) {
            content = lead;
          } else if (isWide(context)) {
            content = _TwoColumns(first: lead, second: figures);
          } else {
            content = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _lead(context, actions: false),
                figures,
                _actions(context),
              ],
            );
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 26),
            child: content,
          );
        },
      ),
    );
  }

  Widget _lead(BuildContext context, {bool actions = true}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (eyebrow != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: MonoLabel(eyebrow!),
        ),
      if (title != null) DisplayTitle(title!),
      if (caption != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(caption!, style: context.statement.caption),
        ),
      ?subheader?.call(context),
      if (actions) _actions(context),
    ],
  );

  Widget _actions(BuildContext context) {
    if (action == null && secondaryActions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          if (action != null)
            FilledButton.icon(
              onPressed: action!.onPressed,
              icon: Icon(action!.icon, size: 18),
              label: Text(action!.label),
            ),
          ...secondaryActions,
        ],
      ),
    );
  }
}

/// Dark teal, and everything on it themed to read there. In both brightnesses:
/// the header is the same colour whichever canvas it sits above.
///
/// A sheet or dialog takes on the theme of the context that opens it, so
/// anything opened from in here should be given [pageContext] instead.
class OnInk extends StatelessWidget {
  const OnInk({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.masthead;
    return Theme(
      data: theme,
      child: CustomPaint(
        painter: const _InkPainter(),
        child: Material(
          type: MaterialType.transparency,
          textStyle: theme.textTheme.bodyMedium,
          child: child,
        ),
      ),
    );
  }
}

/// Runs on well above its own box, so pulling a page down past its top shows
/// more header rather than a band of pale canvas between it and the bar.
/// The navigator's own context: outside the dark header, in the app's theme.
BuildContext pageContext(BuildContext context) => Navigator.of(context).context;

class _InkPainter extends CustomPainter {
  const _InkPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTRB(0, -1200, size.width, size.height),
    Paint()..color = AppPalette.ink,
  );

  @override
  bool shouldRepaint(covariant _InkPainter oldDelegate) => false;
}

/// Where the bar's edge falls between two device pixels, the canvas behind
/// would show through as a hairline. This puts dark under the join.
class _SeamPainter extends CustomPainter {
  const _SeamPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTRB(0, -1, size.width, 1),
    Paint()..color = AppPalette.ink,
  );

  @override
  bool shouldRepaint(covariant _SeamPainter oldDelegate) => false;
}

/// A screen title. Wraps between words, and shrinks only when a single word is
/// wider than the screen — a title broken mid-word reads as a mistake.
class DisplayTitle extends StatelessWidget {
  const DisplayTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scaler = displayScaler(context);
    final base = context.text.displayMedium!;
    final size = text.length <= 14
        ? 52.0
        : text.length <= 26
        ? 42.0
        : 34.0;
    TextStyle at(double s) =>
        base.copyWith(fontSize: s, letterSpacing: s * -0.06, height: 1.04);
    return LayoutBuilder(
      builder: (context, constraints) {
        var widest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: at(size)),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout();
          if (painter.width > widest) widest = painter.width;
          painter.dispose();
        }
        final fit = widest > constraints.maxWidth
            ? size * constraints.maxWidth / widest * 0.98
            : size;
        return Semantics(
          header: true,
          child: Text(text, style: at(fit), textScaler: scaler),
        );
      },
    );
  }
}

/// A large financial figure with its currency symbol set small.
///
/// Takes the already formatted string — "Rs 60,000", or the dots that stand in
/// for a hidden one — so masking stays the caller's decision. Scales down
/// rather than wrapping or clipping when an amount is too long for the line.
class MoneyFigure extends StatelessWidget {
  const MoneyFigure(this.text, {super.key, this.size = 76, this.color});

  final String text;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cut = text.lastIndexOf(' ');
    final style = context.text.displayLarge!.copyWith(
      fontSize: size,
      letterSpacing: size * -0.06,
      height: 1.08,
      color: color,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            if (cut > 0)
              TextSpan(
                text: text.substring(0, cut + 1),
                style: TextStyle(fontSize: size * 0.42, letterSpacing: 0),
              ),
            TextSpan(text: text.substring(cut + 1)),
          ],
        ),
        maxLines: 1,
        style: style,
        textScaler: displayScaler(context),
      ),
    );
  }
}

/// The size to start [MoneyFigure] at for a page's one leading total.
double leadFigureSize(String formatted) {
  final digits = formatted.substring(formatted.lastIndexOf(' ') + 1).length;
  return digits <= 6
      ? 80
      : digits <= 9
      ? 72
      : 64;
}

/// Small capitals in the mono face: dates, table headings, context lines.
class MonoLabel extends StatelessWidget {
  const MonoLabel(this.text, {super.key, this.color, this.textAlign});

  final String text;
  final Color? color;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    // Read out as written, not letter by letter.
    semanticsLabel: text,
    textAlign: textAlign,
    style: context.text.labelSmall?.copyWith(
      letterSpacing: 0.4,
      color: color ?? context.colors.onSurfaceVariant,
    ),
  );
}

/// A state in words, with a dot of the matching colour in front of it.
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.labelSmall?.copyWith(color: color),
        ),
      ),
    ],
  );
}

/// One titled block of the canvas, closed off by a rule.
class StatementSection extends StatelessWidget {
  const StatementSection({
    super.key,
    this.title,
    this.subtitle,
    this.action,
    this.divider = true,
    required this.child,
  });

  final String? title;
  final String? subtitle;
  final Widget? action;
  final bool divider;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gutter = pageGutter(context);
    return Container(
      padding: EdgeInsets.fromLTRB(gutter, kSectionGap, gutter, kSectionGap),
      decoration: divider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: context.statement.strongLine),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            SectionHeader(title: title!, subtitle: subtitle, action: action),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final stacked = isTight(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: context.text.titleLarge),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              subtitle!,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
    if (action == null) return heading;
    // Text buttons pad both sides; without the outer one their label sits on
    // the page margin like everything else.
    final button = TextButtonTheme(
      data: TextButtonThemeData(
        style: TextButtonTheme.of(context).style?.copyWith(
          padding: WidgetStatePropertyAll(
            stacked
                ? const EdgeInsets.only(right: 12)
                : const EdgeInsets.only(left: 12),
          ),
        ),
      ),
      child: action!,
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [heading, button],
      );
    }
    return Row(
      children: [
        Expanded(child: heading),
        button,
      ],
    );
  }
}

/// Two sections side by side where there is room, one above the other where
/// there is not.
class SectionPair extends StatelessWidget {
  const SectionPair({super.key, required this.first, required this.second});

  final StatementSection first;
  final StatementSection second;

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) return Column(children: [first, second]);
    final gutter = pageGutter(context);

    Widget half(StatementSection s) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.title != null) ...[
          SectionHeader(
            title: s.title!,
            subtitle: s.subtitle,
            action: s.action,
          ),
          const SizedBox(height: 14),
        ],
        s.child,
      ],
    );

    return Container(
      padding: EdgeInsets.fromLTRB(gutter, kSectionGap, gutter, kSectionGap),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.statement.strongLine)),
      ),
      child: _TwoColumns(first: half(first), second: half(second)),
    );
  }
}

/// Several figures at once: equal columns under one rule, thin dividers
/// between. Folds onto more rows when the columns would get too tight.
class FigureColumns extends StatelessWidget {
  const FigureColumns({super.key, required this.children, this.perRow});

  final List<Widget> children;

  /// The most to put on one line. All of them, unless told otherwise.
  final int? perRow;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: context.statement.strongLine);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        var across = perRow ?? children.length;
        while (across > 1 && constraints.maxWidth / across < 92 * scale) {
          across--;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var r = 0; r < children.length; r += across)
              Container(
                decoration: BoxDecoration(border: Border(top: line)),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = r; i < r + across; i++)
                        Expanded(
                          child: i >= children.length
                              ? const SizedBox.shrink()
                              : Container(
                                  padding: EdgeInsets.fromLTRB(
                                    i == r ? 0 : 14,
                                    14,
                                    i == r + across - 1 ? 0 : 10,
                                    14,
                                  ),
                                  decoration: i == r
                                      ? null
                                      : BoxDecoration(
                                          border: Border(left: line),
                                        ),
                                  child: children[i],
                                ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One labelled figure. Goes in [FigureColumns].
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.color,
  });

  final String label;
  final String value;
  final String? caption;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final muted = context.text.bodySmall?.copyWith(
      fontSize: 13,
      color: context.colors.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 2, style: muted),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            textScaler: displayScaler(context),
            style: context.text.headlineSmall?.copyWith(
              fontSize: 25,
              fontWeight: FontWeight.w300,
              color: color ?? context.colors.onSurface,
            ),
          ),
        ),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(caption!, style: muted),
          ),
      ],
    );
  }
}

/// A single figure on a ruled line of its own: what it is on the left, how
/// much on the right.
class RuledFigure extends StatelessWidget {
  const RuledFigure({
    super.key,
    required this.label,
    this.note,
    this.tag,
    this.labelAction,
    this.value,
    this.valueColor,
    this.trailing,
    this.onTap,
  });

  final String label;
  final String? note;
  final Widget? tag;
  final Widget? labelAction;
  final String? value;
  final Color? valueColor;

  /// In place of [value], when there is something to do rather than read.
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: context.text.titleSmall),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              note!,
              style: context.text.bodySmall?.copyWith(
                fontSize: 13,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        if (tag != null)
          Padding(padding: const EdgeInsets.only(top: 4), child: tag),
      ],
    );
    final figure =
        trailing ??
        (value == null
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value!,
                  maxLines: 1,
                  textScaler: displayScaler(context),
                  style: context.text.headlineMedium?.copyWith(
                    color: valueColor,
                  ),
                ),
              ));
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.statement.strongLine)),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: isTight(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      words,
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (figure != null) Flexible(child: figure),
                          ?labelAction,
                        ],
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: words),
                      ?labelAction,
                      const SizedBox(width: 12),
                      if (figure != null)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: trailing != null
                                ? double.infinity
                                : amountWidth(context),
                          ),
                          child: figure,
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Column headings over a ledger, on the strong rule.
class LedgerHeading extends StatelessWidget {
  const LedgerHeading({
    super.key,
    required this.left,
    required String this.right,
  }) : total = null;

  /// Heads a group of entries with what they come to, in place of a second
  /// column name.
  const LedgerHeading.total({
    super.key,
    required this.left,
    required String this.total,
  }) : right = null;

  final String left;
  final String? right;
  final String? total;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.statement.rule)),
    ),
    child: Row(
      children: [
        Expanded(child: MonoLabel(left)),
        const SizedBox(width: 12),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: amountWidth(context)),
          child: right != null
              ? MonoLabel(right!, textAlign: TextAlign.end)
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    total!,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}

/// One ledger entry: description on the left, amount on the right, whatever
/// else there is to say underneath each.
class LedgerRow extends StatelessWidget {
  const LedgerRow({
    super.key,
    required this.title,
    this.leading,
    this.meta,
    this.metaLeading,
    this.amount,
    this.amountColor,
    this.amountNote,
    this.amountNoteColor,
    this.trailing,
    this.onTap,
    this.divider = true,
    this.titleLines = 2,
  });

  final String title;
  final Widget? leading;
  final String? meta;

  /// A small mark in front of [meta] — a category's dot.
  final Widget? metaLeading;
  final String? amount;
  final Color? amountColor;
  final String? amountNote;
  final Color? amountNoteColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  final int titleLines;

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;
    final stacked = isTight(context);
    final figure = amount == null
        ? null
        : AmountColumn(
            amount: amount!,
            color: amountColor,
            note: amountNote,
            noteColor: amountNoteColor,
            alignStart: stacked,
          );
    return Container(
      decoration: divider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: context.semantic.subtleBorder),
              ),
            )
          : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: titleLines,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall,
                        ),
                        if (meta != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(
                              children: [
                                if (metaLeading != null) ...[
                                  metaLeading!,
                                  const SizedBox(width: 7),
                                ],
                                Expanded(
                                  child: Text(
                                    meta!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.labelSmall?.copyWith(
                                      color: muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (stacked && figure != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: figure,
                          ),
                      ],
                    ),
                  ),
                  if (!stacked && figure != null) ...[
                    const SizedBox(width: 14),
                    figure,
                  ],
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An amount and what qualifies it, right-aligned, never more than about half
/// the line: past that the figure shrinks so the description keeps its room.
class AmountColumn extends StatelessWidget {
  const AmountColumn({
    super.key,
    required this.amount,
    this.color,
    this.note,
    this.noteColor,
    this.alignStart = false,
  });

  /// For an amount on a line of its own, under the description.
  final bool alignStart;
  final String amount;
  final Color? color;
  final String? note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: alignStart ? double.infinity : amountWidth(context),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignStart ? Alignment.centerLeft : Alignment.centerRight,
        child: Column(
          crossAxisAlignment: alignStart
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(amount, style: ledgerAmountStyle(context, color: color)),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  note!,
                  style: context.text.labelSmall?.copyWith(
                    color: noteColor ?? context.colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The most an amount may take of a line it shares with a description.
double amountWidth(BuildContext context) =>
    (columnWidth(context) * 0.48).clamp(100, 240);

TextStyle ledgerAmountStyle(BuildContext context, {Color? color}) =>
    context.text.labelMedium!.copyWith(
      fontSize: 14.5,
      letterSpacing: -0.2,
      color: color ?? context.colors.onSurface,
    );

/// Filters as tabs: plain words on a rule, the chosen one underlined.
class UnderlineTabs<T> extends StatelessWidget {
  const UnderlineTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
  });

  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onSelected;

  /// Inside the scroll view, so tabs slide out past the page margin.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.statement.strongLine)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: padding,
          child: Row(
            children: [
              for (final item in items) _tab(context, item.value, item.label),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, T value, String label) {
    final on = value == selected;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: () => onSelected(value),
        // The gap to the next tab belongs to this one's touch target, so a
        // short word like "All" is still easy to hit.
        child: Padding(
          padding: const EdgeInsets.only(right: 24),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  width: 2,
                  color: on ? context.colors.onSurface : Colors.transparent,
                ),
              ),
            ),
            child: Text(
              label,
              style: context.text.labelLarge?.copyWith(
                fontSize: 14.5,
                fontWeight: on ? FontWeight.w500 : FontWeight.w400,
                color: on
                    ? context.colors.onSurface
                    : context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Steps through months, with the chosen one in italics between the arrows.
class MonthStepper extends StatelessWidget {
  const MonthStepper({
    super.key,
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          label,
          style: context.statement.caption.copyWith(fontSize: 21),
        ),
      ),
      const SizedBox(width: 6),
      IconButton(
        tooltip: 'Previous month',
        onPressed: onPrevious,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      IconButton(
        tooltip: 'Next month',
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}

/// Nothing here yet, and what to do about it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.action,
    this.padding,
  });

  final String title;
  final String message;
  final Widget? action;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          padding ??
          EdgeInsets.symmetric(horizontal: pageGutter(context), vertical: 36),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.statement.caption.copyWith(
                  fontSize: 22,
                  color: context.colors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A line of explanation with a small icon. No box: the rules around it
/// already do the grouping.
class NoteLine extends StatelessWidget {
  const NoteLine(this.text, {super.key, required this.icon, this.color});

  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(
          icon,
          size: 17,
          color: color ?? context.colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          style: context.text.bodySmall?.copyWith(
            color: color ?? context.colors.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );
}

/// The red that shows behind a row as it is swiped away.
class DeleteBackground extends StatelessWidget {
  const DeleteBackground({super.key});

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.only(right: 16),
    color: context.semantic.negativeSurface,
    child: Icon(Icons.delete_outline_rounded, color: context.semantic.negative),
  );
}
