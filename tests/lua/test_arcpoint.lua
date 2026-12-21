import "device/arcpoint"

test("planned guide: release, apex and landing agree with the camera samples", function()
	for _, p in ipairs({ { 0, 1, 2, 0 }, { 1, 3, -1, 5 }, { 2, 5, -4, 0 } }) do
		local x, y, z = tw.arcpoint(1, 2, 0, 2, -3, 10, 10, p[1])
		expect.eq(x, p[2])
		expect.eq(y, p[3])
		expect.eq(z, p[4])
	end
end)
