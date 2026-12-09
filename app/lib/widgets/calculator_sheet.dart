import 'package:coach_core/coach_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// Bouton de barre d'application qui ouvre la calculatrice.
class CalculatorButton extends StatelessWidget {
  const CalculatorButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Calculatrice',
        icon: const Icon(Icons.calculate_outlined),
        onPressed: () => showCalculator(context),
      );
}

Future<void> showCalculator(BuildContext context) {
  final calc = AppScope.of(context).calculator;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: CalculatorPanel(calc: calc),
    ),
  );
}

/// Calculatrice scientifique : complexes, polaire, exposants, mode degrés.
class CalculatorPanel extends StatefulWidget {
  const CalculatorPanel({super.key, required this.calc});
  final Calculator calc;

  @override
  State<CalculatorPanel> createState() => _CalculatorPanelState();
}

class _CalculatorPanelState extends State<CalculatorPanel> {
  final ctrl = TextEditingController();
  final focus = FocusNode();

  Calculator get c => widget.calc;

  @override
  void dispose() {
    ctrl.dispose();
    focus.dispose();
    super.dispose();
  }

  void _insert(String s) {
    final sel = ctrl.selection;
    final text = ctrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final t = text.replaceRange(start, end, s);
    // place le curseur dans les parenthèses d'une fonction : « sin( » → sin(|)
    var caret = start + s.length;
    if (s.endsWith('()')) caret -= 1;
    ctrl.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: caret));
    focus.requestFocus();
  }

  void _run() {
    if (ctrl.text.trim().isEmpty) return;
    setState(() => c.evaluate(ctrl.text));
    if (c.history.first.ok) ctrl.clear();
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final n = context.nn;
    const keys = [
      ('π', 'π'), ('j', 'j'), ('√', '√()'), ('^', '^'), ('x²', '²'), ('×10ⁿ', '×10^'),
      ('∠', '∠'), ('°', '°'), ('(', '('), (')', ')'), ('Ans', 'Ans'), ('E', 'E'),
      ('sin', 'sin()'), ('cos', 'cos()'), ('tan', 'tan()'), ('arctan', 'arctan()'), ('ln', 'ln()'), ('log', 'log()'),
      ('eˣ', 'exp()'), ('|z|', 'abs()'), ('arg', 'arg()'), ('Re', 're()'), ('Im', 'im()'), (';', ';'),
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('Calculatrice', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
            SegmentedButton<bool>(
              style: const ButtonStyle(visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              segments: const [ButtonSegment(value: true, label: Text('DEG')), ButtonSegment(value: false, label: Text('RAD'))],
              selected: {c.degrees},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => c.degrees = v.first),
            ),
            IconButton(tooltip: 'Effacer l\'historique', icon: const Icon(Icons.delete_outline), onPressed: () => setState(c.clear)),
          ]),
          const SizedBox(height: 6),
          Flexible(
            child: c.history.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Exemples : 230√2 · (10+5j)/(3−4j) · 10∠30 + 5∠−45 · 4,7x10^-6 · sin(30) en degrés · Ans×2',
                      style: TextStyle(color: n.mid, fontSize: 12.5),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    shrinkWrap: true,
                    itemCount: c.history.length,
                    itemBuilder: (_, i) {
                      final e = c.history[i];
                      return InkWell(
                        onTap: () => _insert(e.input),
                        onLongPress: e.ok
                            ? () {
                                Clipboard.setData(ClipboardData(text: e.display.first));
                                ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Résultat copié')));
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(e.input, style: TextStyle(fontFamily: kFontMono, color: n.mid, fontSize: 13)),
                            for (final d in e.display)
                              Text(
                                e.ok ? '= $d' : d,
                                style: TextStyle(fontFamily: kFontMono, fontSize: e.ok ? 18 : 13, color: e.ok ? n.fg : NColors.red),
                              ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('calc-input'),
            controller: ctrl,
            focusNode: focus,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontFamily: kFontMono, fontSize: 17),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _run(),
            decoration: InputDecoration(
              hintText: 'Expression (virgule décimale)',
              suffixIcon: IconButton(key: const Key('calc-equals'), icon: const Icon(Icons.keyboard_return), onPressed: _run),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (label, ins) in keys)
              SizedBox(
                width: 56,
                height: 38,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => _insert(ins),
                  child: Text(label, style: const TextStyle(fontSize: 13.5)),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          Text('Appui long sur un résultat pour le copier · touche Entrée pour calculer',
              style: TextStyle(color: n.mid, fontSize: 11.5), textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
