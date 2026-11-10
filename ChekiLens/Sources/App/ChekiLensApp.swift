import SwiftUI
import SwiftData

/// ChekiLens 應用程式入口點
/// - iOS 17.0+（iOS 18+ 優先使用新功能）
/// - 採用 SwiftData + SwiftUI 零第三方依賴架構
@main
struct ChekiLensApp: App {

    /// 共用 ModelContainer，於 App 層注入整個視圖樹
    let sharedModelContainer: ModelContainer

    init() {
        _ = CloudKitSyncManager.shared
        self.sharedModelContainer = ModelContainerProvider.live
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    _ = CloudKitSyncManager.shared
                    await StoreKitManager.shared.initializeStore()
                    await CloudKitSyncManager.shared.refreshAccountStatus()
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
