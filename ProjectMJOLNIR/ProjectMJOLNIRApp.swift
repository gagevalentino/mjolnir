import SwiftData
import SwiftUI

@main
struct ProjectMJOLNIRApp: App {
    private let modelContainer: ModelContainer

    init() {
        do {
            let schema = Schema([
                WorkoutSession.self,
                WorkoutExercise.self,
                WorkoutSet.self,
                TranscriptEvent.self
            ])
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not create local workout database: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(modelContainer)
    }
}
