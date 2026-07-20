import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/src/dart/error/lint_codes.dart';

/// Warns about shallow reactivity limitations.
///
/// Flutter Compositions uses shallow reactivity - only
/// reassigning `.value` triggers updates. Directly
/// mutating properties or array elements will NOT trigger
/// reactive updates.
class ShallowReactivityWarning extends AnalysisRule {
  /// Creates a new [ShallowReactivityWarning] rule
  /// instance.
  ShallowReactivityWarning()
    : super(
        name: 'flutter_compositions_shallow_reactivity',
        description:
            "Direct mutation won't trigger reactive "
            'updates. Reassign the entire value '
            'instead.',
      );

  /// The lint code reported by this rule.
  static const LintCode code = LintCode(
    'flutter_compositions_shallow_reactivity',
    "Direct mutation won't trigger reactive updates. "
        'Reassign the entire value instead.',
    correctionMessage:
        'Reassign the entire value to trigger updates.'
        ' Create a new object/array and assign it to '
        '.value. Example: ref.value = {...ref.value}; '
        'or ref.value = [...ref.value];',
  );

  @override
  LintCode get diagnosticCode => code;

  /// flutter_compositions reactive reference type names.
  static const refTypeNames = {
    'Ref',
    'ComputedRef',
    'WritableComputedRef',
    'CustomRef',
    'ReadonlyCustomRef',
    'ReadonlyRef',
    'WritableRef',
  };

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    final assignmentVisitor = _AssignmentVisitor(this);
    final methodVisitor = _MethodVisitor(this);
    registry
      ..addAssignmentExpression(
        this,
        assignmentVisitor,
      )
      ..addMethodInvocation(this, methodVisitor);
  }
}

class _AssignmentVisitor extends SimpleAstVisitor<void> {
  _AssignmentVisitor(this.rule);

  final ShallowReactivityWarning rule;

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final leftHandSide = node.leftHandSide;

    // `ref.value = x` is the correct usage — never report it.
    if (_isRefValueAccess(leftHandSide)) return;

    // `ref.value[i] = x`, `ref.value.a = x`, `ref.value.a.b = x`,
    // `ref.value.items[0] = x`, ... — any chain rooted at `ref.value`.
    final target = switch (leftHandSide) {
      IndexExpression(:final target) => target,
      PropertyAccess(:final target) => target,
      _ => null,
    };

    if (target != null && _chainRootsAtRefValue(target)) {
      rule.reportAtNode(node);
    }
  }
}

class _MethodVisitor extends SimpleAstVisitor<void> {
  _MethodVisitor(this.rule);

  final ShallowReactivityWarning rule;

  // List of common mutating methods
  static const _mutatingMethods = {
    // List methods
    'add', 'addAll', 'insert', 'insertAll', 'remove', 'removeAt',
    'removeLast', 'removeRange', 'removeWhere', 'retainWhere', 'clear',
    'sort', 'shuffle', 'fillRange', 'setRange', 'setAll',
    // Set methods
    'removeAll', 'retainAll',
    // Map methods
    'putIfAbsent', 'update', 'updateAll', 'addEntries',
  };

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    if (target == null) return;

    if (!_mutatingMethods.contains(node.methodName.name)) return;

    // Report `ref.value.add(...)` and deeper chains like
    // `ref.value.items.add(...)`.
    if (_chainRootsAtRefValue(target)) {
      rule.reportAtNode(node);
    }
  }
}

/// Whether [type] is one of the flutter_compositions ref types.
bool _isRefType(DartType? type) {
  if (type is! InterfaceType) return false;
  return ShallowReactivityWarning.refTypeNames.contains(type.element.name);
}

/// Whether [expr] is exactly a `.value` access on a flutter_compositions
/// ref (checked by the target's static type, not by name alone).
bool _isRefValueAccess(Expression? expr) {
  if (expr is PropertyAccess) {
    return expr.propertyName.name == 'value' &&
        _isRefType(expr.target?.staticType);
  }
  if (expr is PrefixedIdentifier) {
    return expr.identifier.name == 'value' &&
        _isRefType(expr.prefix.staticType);
  }
  return false;
}

/// Walks DOWN the target chain of [expr] and returns true when the chain
/// bottoms out at a `.value` access on a ref, e.g. the `ref.value.a.b`
/// part of `ref.value.a.b.c = x`.
bool _chainRootsAtRefValue(Expression expr) {
  Expression? current = expr;
  while (current != null) {
    if (_isRefValueAccess(current)) return true;
    current = switch (current) {
      PropertyAccess(:final target) => target,
      IndexExpression(:final target) => target,
      _ => null,
    };
  }
  return false;
}
