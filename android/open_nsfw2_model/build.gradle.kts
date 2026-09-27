plugins {
    id("com.android.asset-pack")
}

assetPack {
    packName.set("open_nsfw2_model")
    dynamicDelivery {
        deliveryType.set("install-time")
    }
}
