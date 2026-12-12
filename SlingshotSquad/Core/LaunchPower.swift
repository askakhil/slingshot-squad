struct LaunchPower {
    var minSpeed: Float = 4
    var maxSpeed: Float = 24

    func speed(trigger: Float) -> Float {
        let t = min(max(trigger, 0), 1)
        return minSpeed + (maxSpeed - minSpeed) * t
    }
}
