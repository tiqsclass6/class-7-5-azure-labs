locals {
  # Gate 08 canonical tags. Operators can act only on resources with these Project and Environment values.
  canonical_tags = {
    Project     = "BalericaBank"
    Environment = "SEIR"
    Application = "BalericaLegacyBank"
  }

  # The control instance must not match the Operator policy.
  control_tags = {
    Project     = "OtherProject"
    Environment = "SEIR"
    Application = "ControlResource"
  }

  zones = ["a", "b", "c"]
  tiers = {
    public   = 0
    private1 = 10
    private2 = 20
  }

  # public-a = 10.20.1.0/24, private1-a = 10.20.11.0/24, private2-a = 10.20.21.0/24, and so on.
  subnets = merge([
    for tier, base in local.tiers : {
      for index, zone in local.zones : "${tier}-${zone}" => {
        tier = tier
        zone = "${var.region}${zone}"
        cidr = "${var.network_prefix}.${base + index + 1}.0/24"
      }
    }
  ]...)

  # Only the subnets the lab uses carry the canonical tags. The rest have a Name tag only.
  tagged_subnets = ["public-a", "private1-a", "private1-b"]
}
