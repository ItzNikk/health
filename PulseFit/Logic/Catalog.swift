import Foundation

struct ExerciseInfo: Identifiable, Hashable {
    let name: String
    let muscle: String
    let atHome: Bool
    var id: String { name }
}

enum Catalog {
    static let muscles = ["Chest", "Back", "Legs", "Shoulders", "Arms", "Core", "Full body", "Cardio", "Other"]
    static let kinds = ["Strength", "Home", "Running", "Cycling", "Cardio"]
    static let measurements = ["Height", "Waist", "Chest", "Hips", "Neck", "Left arm", "Right arm", "Forearms", "Thighs", "Calves", "Body fat", "Muscle mass"]

    static let exercises: [ExerciseInfo] = [
        ("Bench press", "Chest", false), ("Incline dumbbell press", "Chest", false), ("Push-up", "Chest", true), ("Cable fly", "Chest", false),
        ("Deadlift", "Back", false), ("Pull-up", "Back", true), ("Barbell row", "Back", false), ("Lat pulldown", "Back", false), ("Seated cable row", "Back", false),
        ("Back squat", "Legs", false), ("Bodyweight squat", "Legs", true), ("Lunge", "Legs", true), ("Romanian deadlift", "Legs", false),
        ("Leg press", "Legs", false), ("Glute bridge", "Legs", true), ("Calf raise", "Legs", true),
        ("Overhead press", "Shoulders", false), ("Lateral raise", "Shoulders", false), ("Pike push-up", "Shoulders", true),
        ("Biceps curl", "Arms", false), ("Triceps pushdown", "Arms", false), ("Dips", "Arms", true), ("Hammer curl", "Arms", false),
        ("Plank (seconds as reps)", "Core", true), ("Crunch", "Core", true), ("Hanging leg raise", "Core", true),
        ("Burpee", "Full body", true), ("Kettlebell swing", "Full body", false), ("Mountain climber", "Cardio", true), ("Jumping jack", "Cardio", true)
    ].map { ExerciseInfo(name: $0.0, muscle: $0.1, atHome: $0.2) }

    static func plan(_ names: [String]) -> [ExerciseLog] {
        names.compactMap { name in
            exercises.first { $0.name == name }.map { ExerciseLog(name: $0.name, muscle: $0.muscle) }
        }
    }

    static let templates: [(name: String, exercises: [String])] = [
        ("Full body", ["Back squat", "Bench press", "Barbell row", "Overhead press", "Plank (seconds as reps)"]),
        ("Push", ["Bench press", "Overhead press", "Incline dumbbell press", "Lateral raise", "Triceps pushdown"]),
        ("Pull", ["Deadlift", "Pull-up", "Seated cable row", "Biceps curl", "Hammer curl"]),
        ("Legs", ["Back squat", "Romanian deadlift", "Lunge", "Leg press", "Calf raise"]),
        ("Home, no equipment", ["Push-up", "Bodyweight squat", "Glute bridge", "Pike push-up", "Plank (seconds as reps)"])
    ]

    static let foods: [(name: String, kcal: Double, p: Double, c: Double, f: Double)] = [
        ("Chapati, 1 medium", 120, 3, 18, 4), ("Cooked rice, 1 cup", 205, 4, 45, 0), ("Dal, 1 bowl", 180, 10, 25, 4),
        ("Paneer, 100 g", 265, 18, 4, 20), ("Curd, 1 cup", 150, 8, 11, 8), ("Egg, 1 large", 72, 6, 0, 5),
        ("Chicken breast, 100 g", 165, 31, 0, 4), ("Milk, 1 glass", 150, 8, 12, 8), ("Banana", 105, 1, 27, 0),
        ("Apple", 95, 0, 25, 0), ("Oats, 40 g dry", 150, 5, 27, 3), ("Peanuts, 30 g", 170, 8, 5, 14),
        ("Bread, 1 slice", 80, 3, 15, 1), ("Whey scoop", 120, 24, 3, 2)
    ]
}
