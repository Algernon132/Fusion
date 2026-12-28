// Remove only the guest's peripheral. Its core and the host keep running.
// Do not write either game's serial registers or synthesize a ready bit.
static void cableStep(int age, unsigned input[2], int raw) {
    if (!age) {
        c[1]->setPeripheral(c[1], mPERIPH_GBA_LINK_PORT, NULL);
        GBASIOLockstepCoordinatorDetach(&bus, &nodes[1]);
    }
    if (age == 150) {
        blocked[1] = 0;
        memset(&nodes[1], 0, sizeof(nodes[1]));
        GBASIOLockstepDriverCreate(&nodes[1], &users[1]);
        GBASIOLockstepCoordinatorAttach(&bus, &nodes[1]);
        c[1]->setPeripheral(c[1], mPERIPH_GBA_LINK_PORT, &nodes[1].d);
    }
    // The new mGBA 0.11.0 driver inherits MULTI, so it never announces
    // a mode change. Let attach events drain, then notify through the guest
    // driver's callback only if the host still has an unknown peer mode.
    if (age == 155) {
        struct GBASIOLockstepPlayer *host = TableLookup(&bus.players, nodes[0].lockstepId);
        struct GBASIOLockstepPlayer *guest = TableLookup(&bus.players, nodes[1].lockstepId);
        CHECK(host && guest && bus.nAttached == 2);
        CHECK(host->playerId == 0 && guest->playerId == 1);
        struct GBASIODriver *d = &nodes[1].d;
        int missing = (int)host->otherModes[1] == -1 && host->mode == GBA_SIO_MULTI &&
                      guest->mode == GBA_SIO_MULTI && d->p->mode == GBA_SIO_MULTI &&
                      !bus.transferActive;
        fprintf(stderr, "MODE,%d,%d,%d,%d\n", host->mode, guest->mode, (int)host->otherModes[1],
                missing && !raw);
        if (missing && !raw) {
            d->setMode(d, GBA_SIO_GPIO);
            d->setMode(d, d->p->mode);
        }
    }
    if (age >= 0 && age < 150) {
        // Without lockstep, stop each core separately at its frame boundary.
        for (int i = 0; i < 2; ++i) {
            c[i]->setKeys(c[i], input[i]);
            unsigned limit = 2000000;
            while (c[i]->frameCounter(c[i]) <= (unsigned)frame) {
                CHECK(--limit);
                c[i]->runLoop(c[i]);
            }
        }
    } else {
        advanceKeys(input[0], input[1]);
    }
}
