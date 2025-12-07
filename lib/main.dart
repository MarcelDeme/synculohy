import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 🔒 Offline cache Firestore – úlohy fungujú aj bez internetu
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sync Úlohy App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData) {
          return const TodoListScreen();
        }
        return const LoginScreen();
      },
    );
  }
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  Future<void> _signInWithGoogle(BuildContext context) async {
    try {
      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) return;

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chyba pri prihlásení cez Google: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Prihlásenie'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Center(
        child: ElevatedButton.icon(
          onPressed: () => _signInWithGoogle(context),
          icon: const Icon(Icons.login),
          label: const Text('Prihlásiť sa s Google'),
        ),
      ),
    );
  }
}

class TodoListScreen extends StatefulWidget {
  const TodoListScreen({super.key});

  @override
  State<TodoListScreen> createState() => _TodoListScreenState();
}

class _TodoListScreenState extends State<TodoListScreen> {
  final _taskController = TextEditingController();
  final _firestore = FirebaseFirestore.instance;

  String get userId => FirebaseAuth.instance.currentUser!.uid;
  String get userName =>
      FirebaseAuth.instance.currentUser!.displayName ?? 'Neznámy používateľ';

  /// users/{uid}/tasks
  CollectionReference<Map<String, dynamic>> _tasksRef(String userId) =>
      _firestore.collection('users').doc(userId).collection('tasks');

  /// Pridanie úlohy
  void _addTask() {
    final text = _taskController.text.trim();
    if (text.isEmpty) return;

    _tasksRef(userId).add({
      'text': text,
      'completed': false,
      'createdAt': FieldValue.serverTimestamp(),
    }).then((_) {
      _taskController.clear();
      debugPrint("Úloha úspešne pridaná!");
    }).catchError((error) {
      debugPrint("Chyba pri pridávaní úlohy: $error");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chyba pri pridávaní úlohy')),
      );
    });
  }

  /// Vymazanie úlohy
  void _deleteTask(String docId) {
    _tasksRef(userId).doc(docId).delete().then((_) {
      debugPrint("Úloha úspešne vymazaná!");
    }).catchError((error) {
      debugPrint("Chyba pri mazaní úlohy: $error");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chyba pri mazaní úlohy')),
      );
    });
  }

  /// Editácia textu úlohy
  void _editTask(String docId, String newText) {
    _tasksRef(userId).doc(docId).update({
      'text': newText,
    }).then((_) {
      debugPrint("Úloha úspešne aktualizovaná!");
    }).catchError((error) {
      debugPrint("Chyba pri aktualizácii úlohy: $error");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chyba pri aktualizácii úlohy')),
      );
    });
  }

  /// Prepnutie stavu completed
  void _toggleTaskStatus(String docId, bool isDone) {
    _tasksRef(userId).doc(docId).update({
      'completed': !isDone,
    }).then((_) {
      debugPrint("Stav úlohy úspešne zmenený!");
    }).catchError((error) {
      debugPrint("Chyba pri aktualizácii stavu úlohy: $error");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chyba pri aktualizácii stavu úlohy')),
      );
    });
  }

  /// Dialóg na editáciu textu úlohy
  void _showEditTaskDialog(String docId, String currentText) {
    _taskController.text = currentText;
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Upraviť úlohu'),
          content: TextField(
            controller: _taskController,
            decoration: const InputDecoration(labelText: 'Nový názov'),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Zrušiť'),
              onPressed: () {
                _taskController.clear();
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('Uložiť'),
              onPressed: () {
                final newText = _taskController.text.trim();
                if (newText.isNotEmpty) {
                  _editTask(docId, newText);
                }
                _taskController.clear();
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _taskController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync Úlohy App'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Vitaj, $userName!',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _taskController,
                    decoration: const InputDecoration(
                      labelText: 'Pridaj úlohu...',
                    ),
                    onSubmitted: (_) => _addTask(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: _addTask,
                  tooltip: 'Pridať úlohu',
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _tasksRef(userId)
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Chyba načítania: ${snapshot.error}'),
                  );
                }
                final tasks = snapshot.data?.docs ?? [];
                if (tasks.isEmpty) {
                  return const Center(
                    child: Text('Zatiaľ nemáš žiadne úlohy.'),
                  );
                }
                return ListView.builder(
                  itemCount: tasks.length,
                  itemBuilder: (context, index) {
                    final doc = tasks[index];
                    final data = doc.data();
                    final docId = doc.id;
                    final isDone = (data['completed'] as bool?) ?? false;
                    final text = (data['text'] as String?) ?? '';

                    return ListTile(
                      title: Text(
                        text,
                        style: TextStyle(
                          decoration:
                              isDone ? TextDecoration.lineThrough : null,
                          color: isDone ? Colors.grey : Colors.black,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit),
                            onPressed: () => _showEditTaskDialog(docId, text),
                          ),
                          IconButton(
                            icon: Icon(
                              isDone
                                  ? Icons.check_box
                                  : Icons.check_box_outline_blank,
                              color: isDone ? Colors.green : null,
                            ),
                            onPressed: () => _toggleTaskStatus(docId, isDone),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.redAccent),
                            onPressed: () => _deleteTask(docId),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
