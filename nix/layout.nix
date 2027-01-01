rec {
  sdPartitionId = "26d6d606-6a64-4832-818c-1234ad2a606f";
  sdDiskId = "e6a10e0d-f606-4a46-869c-6e32ce03b649";
  sdFsId = "4878f606-0743-46a1-92eb-77c7f450f606";
  sdRootDevice = "/dev/disk/by-partuuid/${sdPartitionId}";
  sdRootLabel = "tb-nixos";
  emmcPartitionId = "0fbbafa2-4aa9-4490-8983-5329328505fd";
  emmcRootDevice = "/dev/disk/by-partuuid/${emmcPartitionId}";
}
