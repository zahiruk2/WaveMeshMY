CARRIERS: list[dict] = [
    {"carrier": "Maxis", "mncs": [12, 17]},
    {"carrier": "CelcomDigi", "mncs": [13, 19, 16, 10]},
    {"carrier": "U Mobile", "mncs": [18]},
    {"carrier": "Unifi", "mncs": [153, 11]},
    {"carrier": "Yes", "mncs": [152]},
]

MNC_TO_CARRIER: dict[int, str] = {
    mnc: c["carrier"] for c in CARRIERS for mnc in c["mncs"]
}

MCC_MALAYSIA = 502
