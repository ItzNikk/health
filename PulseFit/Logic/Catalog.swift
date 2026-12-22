import Foundation

struct ExerciseInfo: Identifiable, Hashable {
    let name: String
    let muscle: String
    let equipment: String
    let type: ExerciseType
    var atHome: Bool { equipment == "Bodyweight" }
    var id: String { name }

    init(name: String, muscle: String, equipment: String = "Barbell", type: ExerciseType = .weightReps) {
        self.type = type
        self.name = name
        self.muscle = muscle
        self.equipment = equipment
    }
}

enum Catalog {
    static let muscles = ["Chest", "Back", "Lats", "Upper Back", "Lower Back", "Traps", "Shoulders", "Biceps", "Triceps", "Forearms", "Abdominals", "Quadriceps", "Hamstrings", "Glutes", "Calves", "Full Body", "Cardio", "Other"]
    static let equipments = ["Barbell", "Dumbbell", "Cable", "Machine", "Bodyweight", "Kettlebell"]
    static let kinds = ["Strength", "Home", "Running", "Cycling", "Cardio"]
    static let measurements = ["Height", "Waist", "Chest", "Hips", "Neck", "Left arm", "Right arm", "Forearms", "Thighs", "Calves", "Body fat", "Muscle mass"]

    private struct Database: Decodable {
        struct Entry: Decodable { let n, m, e, t, i: String }
        let images: [String: String]
        let extra: [Entry]
    }

    /// free-exercise-db (public domain).
    private static let database: Database = Bundle.main.url(forResource: "exercises", withExtension: "json")
        .flatMap { try? JSONDecoder().decode(Database.self, from: Data(contentsOf: $0)) } ?? Database(images: [:], extra: [])

    static let images: [String: String] = database.images.merging(database.extra.map { ($0.n, $0.i) }) { first, _ in first }

    static let exercises: [ExerciseInfo] = core + database.extra.map {
        ExerciseInfo(name: $0.n, muscle: $0.m, equipment: $0.e, type: ExerciseType(rawValue: $0.t) ?? .weightReps)
    }

    static let byName = Dictionary(exercises.map { ($0.name, $0) }) { first, _ in first }

    static let core: [ExerciseInfo] = {
        let rows: [(String, String, String, ExerciseType)] = [
        ("Straight Leg Deadlift", "Hamstrings", "Barbell", .weightReps),
        ("Iso-Lateral Chest Press (Machine)", "Chest", "Machine", .weightReps),
        ("Chest Fly (Machine)", "Chest", "Machine", .weightReps),
        ("Single Arm Cable Row", "Upper Back", "Cable", .weightReps),
        ("Single Arm Lateral Raise (Cable)", "Shoulders", "Cable", .weightReps),
        ("Hammer Curl (Cable)", "Biceps", "Cable", .weightReps),
        ("21s Bicep Curl", "Biceps", "Barbell", .weightReps),
        ("Behind the Back Curl (Cable)", "Biceps", "Cable", .weightReps),
        ("Behind the Back Wrist Curl (Barbell)", "Forearms", "Barbell", .weightReps),
        ("Seated Wrist Extension (Barbell)", "Forearms", "Barbell", .weightReps),
        ("Bench Press - Wide Grip (Barbell)", "Chest", "Barbell", .weightReps),
        ("Bench Dip", "Triceps", "Bodyweight", .bodyweightReps),
        ("Belt Squat (Machine)", "Quadriceps", "Machine", .weightReps),
        ("Back Extension (Machine)", "Lower Back", "Machine", .weightReps),
        ("Ab Scissors", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Ball Slams", "Full Body", "Other", .bodyweightReps),
        ("Band Pullaparts", "Shoulders", "Other", .bodyweightReps),
        ("Battle Ropes", "Cardio", "Other", .duration),
        ("Bear Crawl", "Full Body", "Bodyweight", .bodyweightReps),
        ("Bench Press (Barbell)", "Chest", "Barbell", .weightReps),
        ("Incline Bench Press (Barbell)", "Chest", "Barbell", .weightReps),
        ("Decline Bench Press (Barbell)", "Chest", "Barbell", .weightReps),
        ("Bench Press (Dumbbell)", "Chest", "Dumbbell", .weightReps),
        ("Incline Bench Press (Dumbbell)", "Chest", "Dumbbell", .weightReps),
        ("Decline Bench Press (Dumbbell)", "Chest", "Dumbbell", .weightReps),
        ("Bench Press (Smith Machine)", "Chest", "Machine", .weightReps),
        ("Incline Bench Press (Smith Machine)", "Chest", "Machine", .weightReps),
        ("Chest Fly (Dumbbell)", "Chest", "Dumbbell", .weightReps),
        ("Incline Chest Fly (Dumbbell)", "Chest", "Dumbbell", .weightReps),
        ("Cable Fly Crossovers", "Chest", "Cable", .weightReps),
        ("Low Cable Fly Crossovers", "Chest", "Cable", .weightReps),
        ("Chest Press (Machine)", "Chest", "Machine", .weightReps),
        ("Incline Chest Press (Machine)", "Chest", "Machine", .weightReps),
        ("Butterfly (Pec Deck)", "Chest", "Other", .weightReps),
        ("Push Up", "Chest", "Bodyweight", .bodyweightReps),
        ("Incline Push Ups", "Chest", "Bodyweight", .bodyweightReps),
        ("Decline Push Up", "Chest", "Bodyweight", .bodyweightReps),
        ("Chest Dip", "Chest", "Bodyweight", .bodyweightReps),
        ("Chest Dip (Weighted)", "Chest", "Bodyweight", .weightedBodyweight),
        ("Chest Dip (Assisted)", "Chest", "Machine", .assisted),
        ("Lat Pulldown (Cable)", "Lats", "Cable", .weightReps),
        ("Lat Pulldown - Close Grip (Cable)", "Lats", "Cable", .weightReps),
        ("Straight Arm Lat Pulldown (Cable)", "Lats", "Cable", .weightReps),
        ("Pull Up", "Lats", "Bodyweight", .bodyweightReps),
        ("Pull Up (Weighted)", "Lats", "Bodyweight", .weightedBodyweight),
        ("Pull Up (Assisted)", "Lats", "Machine", .assisted),
        ("Chin Up", "Lats", "Bodyweight", .bodyweightReps),
        ("Chin Up (Weighted)", "Lats", "Bodyweight", .weightedBodyweight),
        ("Bent Over Row (Barbell)", "Upper Back", "Barbell", .weightReps),
        ("Pendlay Row (Barbell)", "Upper Back", "Barbell", .weightReps),
        ("T Bar Row", "Upper Back", "Barbell", .weightReps),
        ("Dumbbell Row", "Upper Back", "Dumbbell", .weightReps),
        ("Seated Cable Row - V Grip (Cable)", "Upper Back", "Cable", .weightReps),
        ("Seated Row (Machine)", "Upper Back", "Machine", .weightReps),
        ("Chest Supported Incline Row (Dumbbell)", "Upper Back", "Dumbbell", .weightReps),
        ("Face Pull", "Upper Back", "Barbell", .weightReps),
        ("Inverted Row", "Upper Back", "Bodyweight", .bodyweightReps),
        ("Back Extension (Hyperextension)", "Lower Back", "Bodyweight", .bodyweightReps),
        ("Back Extension (Weighted Hyperextension)", "Lower Back", "Other", .weightReps),
        ("Good Morning (Barbell)", "Lower Back", "Barbell", .weightReps),
        ("Shrug (Barbell)", "Traps", "Barbell", .weightReps),
        ("Shrug (Dumbbell)", "Traps", "Dumbbell", .weightReps),
        ("Upright Row (Barbell)", "Traps", "Barbell", .weightReps),
        ("Hip Thrust (Barbell)", "Glutes", "Barbell", .weightReps),
        ("Hip Thrust (Machine)", "Glutes", "Machine", .weightReps),
        ("Glute Bridge", "Glutes", "Bodyweight", .bodyweightReps),
        ("Cable Pull Through", "Glutes", "Cable", .weightReps),
        ("Hip Abduction (Machine)", "Glutes", "Machine", .weightReps),
        ("Glute Kickback (Cable)", "Glutes", "Cable", .weightReps),
        ("Squat (Barbell)", "Quadriceps", "Barbell", .weightReps),
        ("Front Squat", "Quadriceps", "Barbell", .weightReps),
        ("Squat (Smith Machine)", "Quadriceps", "Machine", .weightReps),
        ("Hack Squat (Machine)", "Quadriceps", "Machine", .weightReps),
        ("Leg Press (Machine)", "Quadriceps", "Machine", .weightReps),
        ("Leg Extension (Machine)", "Quadriceps", "Machine", .weightReps),
        ("Bulgarian Split Squat", "Quadriceps", "Barbell", .weightReps),
        ("Goblet Squat", "Quadriceps", "Barbell", .weightReps),
        ("Walking Lunge (Dumbbell)", "Quadriceps", "Dumbbell", .weightReps),
        ("Lunge", "Quadriceps", "Bodyweight", .bodyweightReps),
        ("Squat (Bodyweight)", "Quadriceps", "Bodyweight", .bodyweightReps),
        ("Step Up (Dumbbell)", "Quadriceps", "Dumbbell", .weightReps),
        ("Hip Adduction (Machine)", "Quadriceps", "Machine", .weightReps),
        ("Romanian Deadlift (Barbell)", "Hamstrings", "Barbell", .weightReps),
        ("Romanian Deadlift (Dumbbell)", "Hamstrings", "Dumbbell", .weightReps),
        ("Lying Leg Curl (Machine)", "Hamstrings", "Machine", .weightReps),
        ("Seated Leg Curl (Machine)", "Hamstrings", "Machine", .weightReps),
        ("Nordic Hamstrings Curls", "Hamstrings", "Bodyweight", .bodyweightReps),
        ("Deadlift (Barbell)", "Back", "Barbell", .weightReps),
        ("Sumo Deadlift", "Back", "Barbell", .weightReps),
        ("Deadlift (Trap bar)", "Back", "Barbell", .weightReps),
        ("Rack Pull", "Back", "Barbell", .weightReps),
        ("Standing Calf Raise (Machine)", "Calves", "Machine", .weightReps),
        ("Standing Calf Raise", "Calves", "Bodyweight", .bodyweightReps),
        ("Seated Calf Raise", "Calves", "Other", .weightReps),
        ("Calf Press (Machine)", "Calves", "Machine", .weightReps),
        ("Overhead Press (Barbell)", "Shoulders", "Barbell", .weightReps),
        ("Overhead Press (Dumbbell)", "Shoulders", "Dumbbell", .weightReps),
        ("Shoulder Press (Dumbbell)", "Shoulders", "Dumbbell", .weightReps),
        ("Shoulder Press (Machine Plates)", "Shoulders", "Machine", .weightReps),
        ("Arnold Press (Dumbbell)", "Shoulders", "Dumbbell", .weightReps),
        ("Lateral Raise (Dumbbell)", "Shoulders", "Dumbbell", .weightReps),
        ("Lateral Raise (Cable)", "Shoulders", "Cable", .weightReps),
        ("Lateral Raise (Machine)", "Shoulders", "Machine", .weightReps),
        ("Front Raise (Dumbbell)", "Shoulders", "Dumbbell", .weightReps),
        ("Rear Delt Reverse Fly (Dumbbell)", "Shoulders", "Dumbbell", .weightReps),
        ("Rear Delt Reverse Fly (Machine)", "Shoulders", "Machine", .weightReps),
        ("Pike Pushup", "Shoulders", "Bodyweight", .bodyweightReps),
        ("Handstand Push Up", "Shoulders", "Bodyweight", .bodyweightReps),
        ("Bicep Curl (Barbell)", "Biceps", "Barbell", .weightReps),
        ("EZ Bar Biceps Curl", "Biceps", "Barbell", .weightReps),
        ("Bicep Curl (Dumbbell)", "Biceps", "Dumbbell", .weightReps),
        ("Hammer Curl (Dumbbell)", "Biceps", "Dumbbell", .weightReps),
        ("Seated Incline Curl (Dumbbell)", "Biceps", "Dumbbell", .weightReps),
        ("Bicep Curl (Cable)", "Biceps", "Cable", .weightReps),
        ("Preacher Curl (Barbell)", "Biceps", "Barbell", .weightReps),
        ("Preacher Curl (Machine)", "Biceps", "Machine", .weightReps),
        ("Concentration Curl", "Biceps", "Other", .weightReps),
        ("Triceps Pushdown", "Triceps", "Other", .weightReps),
        ("Triceps Rope Pushdown", "Triceps", "Other", .weightReps),
        ("Overhead Triceps Extension (Cable)", "Triceps", "Cable", .weightReps),
        ("Triceps Extension (Dumbbell)", "Triceps", "Dumbbell", .weightReps),
        ("Skullcrusher (Barbell)", "Triceps", "Barbell", .weightReps),
        ("Bench Press - Close Grip (Barbell)", "Triceps", "Barbell", .weightReps),
        ("Triceps Dip", "Triceps", "Bodyweight", .bodyweightReps),
        ("Triceps Dip (Weighted)", "Triceps", "Bodyweight", .weightedBodyweight),
        ("Triceps Dip (Assisted)", "Triceps", "Machine", .assisted),
        ("Wrist Curl (Barbell)", "Forearms", "Barbell", .weightReps),
        ("Reverse Curl (Barbell)", "Forearms", "Barbell", .weightReps),
        ("Dead Hang", "Forearms", "Bodyweight", .duration),
        ("Plank", "Abdominals", "Bodyweight", .duration),
        ("Side Plank", "Abdominals", "Bodyweight", .duration),
        ("Crunch", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Cable Crunch", "Abdominals", "Cable", .weightReps),
        ("Hanging Leg Raise", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Hanging Knee Raise", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Ab Wheel", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Russian Twist (Bodyweight)", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Sit Up", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Leg Raise Parallel Bars", "Abdominals", "Bodyweight", .bodyweightReps),
        ("Crunch (Weighted)", "Abdominals", "Other", .weightReps),
        ("Burpee", "Full Body", "Bodyweight", .bodyweightReps),
        ("Kettlebell Swing", "Full Body", "Kettlebell", .weightReps),
        ("Turkish Get Up", "Full Body", "Other", .weightReps),
        ("Farmers Walk", "Full Body", "Other", .weightDistance),
        ("Thruster (Barbell)", "Full Body", "Barbell", .weightReps),
        ("Clean and Press", "Full Body", "Barbell", .weightReps),
        ("Power Clean", "Full Body", "Barbell", .weightReps),
        ("Snatch", "Full Body", "Barbell", .weightReps),
        ("Mountain Climber", "Cardio", "Bodyweight", .bodyweightReps),
        ("Jumping Jack", "Cardio", "Bodyweight", .bodyweightReps),
        ("Jump Rope", "Cardio", "Bodyweight", .duration),
        ("Rowing Machine", "Cardio", "Machine", .distanceDuration),
        ("Air Bike", "Cardio", "Machine", .distanceDuration),
        ("Treadmill", "Cardio", "Machine", .distanceDuration),
        ("Running", "Cardio", "Machine", .distanceDuration),
        ("Walking", "Cardio", "Machine", .distanceDuration),
        ("Cycling", "Cardio", "Machine", .distanceDuration),
        ("Elliptical Trainer", "Cardio", "Machine", .distanceDuration),
        ("Stair Machine (Steps)", "Cardio", "Machine", .duration),
        ("Swimming", "Cardio", "Machine", .distanceDuration)
        ]
        return rows.map { ExerciseInfo(name: $0.0, muscle: $0.1, equipment: $0.2, type: $0.3) }
    }()

    /// Names used by earlier app versions.
    static let renames: [String: String] = [
        "Bench press": "Bench Press (Barbell)", "Incline bench press": "Incline Bench Press (Barbell)", "Dumbbell bench press": "Bench Press (Dumbbell)", "Incline dumbbell press": "Incline Bench Press (Dumbbell)", "Dumbbell fly": "Chest Fly (Dumbbell)", "Cable fly": "Cable Fly Crossovers", "Chest press machine": "Chest Press (Machine)", "Pec deck": "Butterfly (Pec Deck)", "Push-up": "Push Up", "Chest dip": "Chest Dip", "Lat pulldown": "Lat Pulldown (Cable)", "Straight-arm pulldown": "Straight Arm Lat Pulldown (Cable)", "Pull-up": "Pull Up", "Assisted pull-up": "Pull Up (Assisted)", "Chin-up": "Chin Up", "Barbell row": "Bent Over Row (Barbell)", "T-bar row": "T Bar Row", "Dumbbell row": "Dumbbell Row", "Seated cable row": "Seated Cable Row - V Grip (Cable)", "Face pull": "Face Pull", "Back extension": "Back Extension (Hyperextension)", "Hip thrust": "Hip Thrust (Barbell)", "Glute bridge": "Glute Bridge", "Back squat": "Squat (Barbell)", "Front squat": "Front Squat", "Hack squat": "Hack Squat (Machine)", "Leg press": "Leg Press (Machine)", "Leg extension": "Leg Extension (Machine)", "Bulgarian split squat": "Bulgarian Split Squat", "Goblet squat": "Goblet Squat", "Walking lunge": "Walking Lunge (Dumbbell)", "Bodyweight squat": "Squat (Bodyweight)", "Romanian deadlift": "Romanian Deadlift (Barbell)", "Lying leg curl": "Lying Leg Curl (Machine)", "Seated leg curl": "Seated Leg Curl (Machine)", "Deadlift": "Deadlift (Barbell)", "Calf raise": "Standing Calf Raise", "Seated calf raise": "Seated Calf Raise", "Overhead press": "Overhead Press (Barbell)", "Dumbbell shoulder press": "Shoulder Press (Dumbbell)", "Shoulder press machine": "Shoulder Press (Machine Plates)", "Lateral raise": "Lateral Raise (Dumbbell)", "Cable lateral raise": "Lateral Raise (Cable)", "Front raise": "Front Raise (Dumbbell)", "Rear delt fly": "Rear Delt Reverse Fly (Dumbbell)", "Pike push-up": "Pike Pushup", "Barbell curl": "Bicep Curl (Barbell)", "EZ-bar curl": "EZ Bar Biceps Curl", "Biceps curl": "Bicep Curl (Dumbbell)", "Hammer curl": "Hammer Curl (Dumbbell)", "Incline dumbbell curl": "Seated Incline Curl (Dumbbell)", "Cable curl": "Bicep Curl (Cable)", "Triceps pushdown": "Triceps Pushdown", "Overhead triceps extension": "Overhead Triceps Extension (Cable)", "Skull crusher": "Skullcrusher (Barbell)", "Dips": "Triceps Dip", "Plank (seconds as reps)": "Plank", "Cable crunch": "Cable Crunch", "Hanging leg raise": "Hanging Leg Raise", "Ab wheel rollout": "Ab Wheel", "Russian twist": "Russian Twist (Bodyweight)", "Kettlebell swing": "Kettlebell Swing", "Turkish get-up": "Turkish Get Up", "Farmer's carry": "Farmers Walk", "Thruster": "Thruster (Barbell)", "Mountain climber": "Mountain Climber", "Jumping jack": "Jumping Jack", "Jump rope": "Jump Rope", "Rowing machine": "Rowing Machine", "Assault bike": "Air Bike"
    ]

    static func plan(_ names: [String]) -> [ExerciseLog] {
        names.compactMap { name in
            exercises.first { $0.name == name }.map { ExerciseLog(name: $0.name, muscle: $0.muscle) }
        }
    }

    static let templates: [(name: String, exercises: [String])] = [
        ("Full body", ["Squat (Barbell)", "Bench Press (Barbell)", "Bent Over Row (Barbell)", "Overhead Press (Barbell)", "Plank"]),
        ("Push", ["Bench Press (Barbell)", "Overhead Press (Barbell)", "Incline Bench Press (Dumbbell)", "Lateral Raise (Dumbbell)", "Triceps Pushdown"]),
        ("Pull", ["Deadlift (Barbell)", "Pull Up", "Seated Cable Row - V Grip (Cable)", "Bicep Curl (Dumbbell)", "Hammer Curl (Dumbbell)"]),
        ("Legs", ["Squat (Barbell)", "Romanian Deadlift (Barbell)", "Lunge", "Leg Press (Machine)", "Standing Calf Raise"]),
        ("Home, no equipment", ["Push Up", "Squat (Bodyweight)", "Glute Bridge", "Pike Pushup", "Plank"])
    ]
}
