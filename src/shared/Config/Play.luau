-- Core play mechanics (fun test 2026-12-13: the game played as an 8-year-old with every number, coin, XP bar,
-- badge and reward hidden). Without the numbers the old loop was only "walk to a square, stand on it":
-- no choice, no skill, nobody to sell to. These mechanics give the hands-on part its own payoff.
-- Every mechanic can be switched off on its own (Enabled = false) without touching the rest.
return table.freeze({
	-- Hungry customers: every guest in the line wants 1–3 schnitzels (a thought bubble with schnitzel icons
	-- and a face that gets sadder while they wait). Walk to the Drop Off table with schnitzels on your head and
	-- they are handed straight to the waiting guests: the schnitzels fly into their hands, they jump and cheer,
	-- and walk away eating. What is left goes onto the table for the seller, as before.
	-- Server: CustomerService.handServe, SellService.deposit. Client: CustomerMoodController.
	Orders = table.freeze({
		Enabled = true,
		MinPieces = 1,
		MaxPieces = 3, -- one piece = one average bake of your ovens (Formulas.pieceUnits)
		Tip = 1.2, -- hand-served orders sell at once, at this price multiplier (no waiting for the seller)
		ServeGap = 0.3, -- s between two guests served one after another (they cheer in turn)
		PatienceSeconds = 18, -- after this the guest looks sad (no penalty: they just want their food)
	}),

	-- Catch the shiny one: a Silver or better bake pops out of the oven as a glowing schnitzel that hops
	-- around the yard. Touch it to catch it (it lands on your stack, worth CatchBonus ×). Not caught in
	-- Lifetime seconds: it hops back onto the belt like a normal bake (nothing is lost).
	-- Server: CatchService. Client: effects in CatchController.
	Catch = table.freeze({
		Enabled = true,
		MinRarity = 2, -- Config.Rarities index: 2 = Silver
		Cooldown = 20, -- at most one loose schnitzel per plot every this many seconds
		Lifetime = 12,
		CatchBonus = 2,
		HopInterval = 0.9, -- s between two hops
		HopSpeed = 14, -- horizontal speed of a hop (studs/s)
		HopUp = 26, -- vertical speed of a hop
		-- where it hops: plot-local X / Z box (the yard between the ovens and the counter)
		Area = table.freeze({ MinX = -34, MaxX = 34, MinZ = -14, MaxZ = 26 }),
	}),

	-- The schnitzel tower on your head leans when you run and turn, and the pieces bounce apart when you jump
	-- (a toy: nothing falls off). Client: StackController.
	Stack = table.freeze({
		Wobble = true,
		Lean = 0.6, -- lean push (rad/s) per stud/s of speed change (start, stop, sharp turn)
		MaxLean = 0.8, -- radians, the whole tower's bend at its top
		JumpBounce = 0.55, -- how far the pieces bounce apart on a jump or a landing
	}),

	-- Tall props (the counter's awning, stalls) fade out when they get between the camera and you, so the
	-- screen is never just a wall of awning. Client: OccluderController.
	Camera = table.freeze({
		FadeOccluders = true,
	}),
})
