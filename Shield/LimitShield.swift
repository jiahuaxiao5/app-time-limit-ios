import ManagedSettings
import ManagedSettingsUI
import UIKit

final class LimitShield: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        let ink = UIColor(red: 0.06, green: 0.16, blue: 0.14, alpha: 1)
        let mint = UIColor(red: 0.75, green: 0.94, blue: 0.79, alpha: 1)
        let label = application.localizedDisplayName ?? "这个应用"
        return ShieldConfiguration(backgroundBlurStyle: nil, backgroundColor: ink,
            icon: UIImage(named: "ShieldMark", in: Bundle(for: LimitShield.self), compatibleWith: nil),
            title: .init(text: "今日额度已用完", color: .white),
            subtitle: .init(text: "\(label) 已达到每日限额。明天恢复使用，也可以回到「应用限时」调整额度。", color: mint),
            primaryButtonLabel: .init(text: "离开应用", color: ink),
            primaryButtonBackgroundColor: mint, secondaryButtonLabel: nil)
    }
}
