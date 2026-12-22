import Foundation

struct ExerciseInfo: Identifiable, Hashable {
    let name: String
    let muscle: String
    let equipment: String
    var atHome: Bool { equipment == "Bodyweight" }
    var id: String { name }

    init(name: String, muscle: String, equipment: String = "Barbell") {
        self.name = name
        self.muscle = muscle
        self.equipment = equipment
    }
}

enum Catalog {
    static let muscles = ["Chest", "Back", "Legs", "Shoulders", "Arms", "Core", "Full body", "Cardio", "Other"]
    static let equipments = ["Barbell", "Dumbbell", "Cable", "Machine", "Bodyweight", "Kettlebell"]
    static let kinds = ["Strength", "Home", "Running", "Cycling", "Cardio"]
    static let measurements = ["Height", "Waist", "Chest", "Hips", "Neck", "Left arm", "Right arm", "Forearms", "Thighs", "Calves", "Body fat", "Muscle mass"]

    static let exercises: [ExerciseInfo] = [
        // Chest
        ("Bench press", "Chest", "Barbell"),
        ("Incline bench press", "Chest", "Barbell"),
        ("Incline dumbbell press", "Chest", "Dumbbell"),
        ("Dumbbell bench press", "Chest", "Dumbbell"),
        ("Dumbbell fly", "Chest", "Dumbbell"),
        ("Cable fly", "Chest", "Cable"),
        ("Chest press machine", "Chest", "Machine"),
        ("Pec deck", "Chest", "Machine"),
        ("Push-up", "Chest", "Bodyweight"),
        ("Chest dip", "Chest", "Bodyweight"),
        // Back
        ("Deadlift", "Back", "Barbell"),
        ("Barbell row", "Back", "Barbell"),
        ("T-bar row", "Back", "Barbell"),
        ("Dumbbell row", "Back", "Dumbbell"),
        ("Lat pulldown", "Back", "Cable"),
        ("Seated cable row", "Back", "Cable"),
        ("Straight-arm pulldown", "Back", "Cable"),
        ("Assisted pull-up", "Back", "Machine"),
        ("Pull-up", "Back", "Bodyweight"),
        ("Chin-up", "Back", "Bodyweight"),
        ("Back extension", "Back", "Bodyweight"),
        // Legs
        ("Back squat", "Legs", "Barbell"),
        ("Front squat", "Legs", "Barbell"),
        ("Romanian deadlift", "Legs", "Barbell"),
        ("Hip thrust", "Legs", "Barbell"),
        ("Bulgarian split squat", "Legs", "Dumbbell"),
        ("Goblet squat", "Legs", "Dumbbell"),
        ("Walking lunge", "Legs", "Dumbbell"),
        ("Leg press", "Legs", "Machine"),
        ("Leg extension", "Legs", "Machine"),
        ("Lying leg curl", "Legs", "Machine"),
        ("Seated leg curl", "Legs", "Machine"),
        ("Hack squat", "Legs", "Machine"),
        ("Bodyweight squat", "Legs", "Bodyweight"),
        ("Lunge", "Legs", "Bodyweight"),
        ("Glute bridge", "Legs", "Bodyweight"),
        ("Calf raise", "Legs", "Bodyweight"),
        ("Seated calf raise", "Legs", "Machine"),
        // Shoulders
        ("Overhead press", "Shoulders", "Barbell"),
        ("Dumbbell shoulder press", "Shoulders", "Dumbbell"),
        ("Lateral raise", "Shoulders", "Dumbbell"),
        ("Rear delt fly", "Shoulders", "Dumbbell"),
        ("Front raise", "Shoulders", "Dumbbell"),
        ("Cable lateral raise", "Shoulders", "Cable"),
        ("Face pull", "Shoulders", "Cable"),
        ("Shoulder press machine", "Shoulders", "Machine"),
        ("Pike push-up", "Shoulders", "Bodyweight"),
        // Arms
        ("Barbell curl", "Arms", "Barbell"),
        ("EZ-bar curl", "Arms", "Barbell"),
        ("Biceps curl", "Arms", "Dumbbell"),
        ("Hammer curl", "Arms", "Dumbbell"),
        ("Incline dumbbell curl", "Arms", "Dumbbell"),
        ("Cable curl", "Arms", "Cable"),
        ("Triceps pushdown", "Arms", "Cable"),
        ("Overhead triceps extension", "Arms", "Cable"),
        ("Skull crusher", "Arms", "Barbell"),
        ("Dips", "Arms", "Bodyweight"),
        // Core
        ("Plank (seconds as reps)", "Core", "Bodyweight"),
        ("Crunch", "Core", "Bodyweight"),
        ("Hanging leg raise", "Core", "Bodyweight"),
        ("Ab wheel rollout", "Core", "Bodyweight"),
        ("Cable crunch", "Core", "Cable"),
        ("Russian twist", "Core", "Bodyweight"),
        // Full body & Cardio
        ("Burpee", "Full body", "Bodyweight"),
        ("Kettlebell swing", "Full body", "Kettlebell"),
        ("Turkish get-up", "Full body", "Kettlebell"),
        ("Farmer's carry", "Full body", "Dumbbell"),
        ("Thruster", "Full body", "Barbell"),
        ("Mountain climber", "Cardio", "Bodyweight"),
        ("Jumping jack", "Cardio", "Bodyweight"),
        ("Jump rope", "Cardio", "Bodyweight"),
        ("Rowing machine", "Cardio", "Machine"),
        ("Assault bike", "Cardio", "Machine")
    ].map { ExerciseInfo(name: $0.0, muscle: $0.1, equipment: $0.2) }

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
