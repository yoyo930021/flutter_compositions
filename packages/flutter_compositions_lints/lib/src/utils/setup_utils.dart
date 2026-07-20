import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

/// Returns whether [node] is the `setup()` method of a class whose
/// superclass chain reaches `CompositionWidget`.
///
/// Uses the resolved element model so indirect inheritance
/// (`class Base extends CompositionWidget {}` then `class Foo extends Base`)
/// is recognized. Falls back to the syntactic superclass name when
/// resolution is unavailable.
bool isCompositionWidgetSetup(MethodDeclaration node) {
  if (node.name.lexeme != 'setup') return false;

  final classNode = node.thisOrAncestorOfType<ClassDeclaration>();
  if (classNode == null) return false;

  final element = classNode.declaredFragment?.element;
  if (element != null) {
    return element.allSupertypes
        .any((type) => type.element.name == 'CompositionWidget');
  }

  // Fallback: syntactic check on the direct superclass only.
  return classNode.extendsClause?.superclass.name.lexeme ==
      'CompositionWidget';
}

/// Collects every builder function returned from anywhere inside a setup()
/// body — including returns nested in `if`/`switch` — without descending
/// into nested function expressions (their returns are not setup's).
List<FunctionExpression> collectReturnedBuilders(FunctionBody body) {
  if (body is ExpressionFunctionBody) {
    final expression = body.expression;
    return [if (expression is FunctionExpression) expression];
  }

  final collector = _ReturnedBuilderCollector();
  body.visitChildren(collector);
  return collector.builders;
}

class _ReturnedBuilderCollector extends RecursiveAstVisitor<void> {
  final List<FunctionExpression> builders = [];

  @override
  void visitFunctionExpression(FunctionExpression node) {
    // Do not descend into nested functions.
  }

  @override
  void visitReturnStatement(ReturnStatement node) {
    final expression = node.expression;
    if (expression is FunctionExpression) {
      builders.add(expression);
    }
    super.visitReturnStatement(node);
  }
}
