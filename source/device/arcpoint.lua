-- One planned flight sample for the shoulder camera, the guide and its
-- simulator bounds. Keep the arithmetic order and return three scalars.
import "core/tw"

function tw.arcpoint(x, y, h, vx, vy, vz, g, t)
	return x + vx * t, y + vy * t, h + vz * t - 0.5 * g * t * t
end
