/// Named task markers with stable database and synchronization keys.
enum TaskColor {
  red('red'),
  orange('orange'),
  yellow('yellow'),
  green('green'),
  blue('blue'),
  purple('purple');

  const TaskColor(this.key);

  final String key;

  static TaskColor? tryParse(String? key) => switch (key) {
    'red' => red,
    'orange' => orange,
    'yellow' => yellow,
    'green' => green,
    'blue' => blue,
    'purple' => purple,
    _ => null,
  };
}
