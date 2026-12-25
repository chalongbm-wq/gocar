package com.gocar.app.car

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.text.SpannableString
import android.text.Spanned
import androidx.car.app.CarAppService
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.Session
import androidx.car.app.model.Action
import androidx.car.app.model.CarLocation
import androidx.car.app.model.Distance
import androidx.car.app.model.DistanceSpan
import androidx.car.app.model.ItemList
import androidx.car.app.model.Metadata
import androidx.car.app.model.Place
import androidx.car.app.model.PlaceListMapTemplate
import androidx.car.app.model.PlaceMarker
import androidx.car.app.model.Row
import androidx.car.app.model.Template
import androidx.car.app.validation.HostValidator

/**
 * Official Android for Cars App Library service displaying EV Charging stations
 * using [PlaceListMapTemplate] with native map pins and one-tap navigation.
 */
class GoCarEvCarAppService : CarAppService() {
    override fun createHostValidator(): HostValidator {
        return if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            HostValidator.ALLOW_ALL_HOSTS_VALIDATOR
        } else {
            HostValidator.Builder(applicationContext)
                .addAllowedHosts(androidx.car.app.R.array.hosts_allowlist_sample)
                .build()
        }
    }

    override fun onCreateSession(): Session = GoCarEvSession()
}

private class GoCarEvSession : Session() {
    override fun onCreateScreen(intent: Intent): Screen = EvStationListScreen(carContext)
}

private data class NativeEvStation(
    val name: String,
    val subtitle: String,
    val latitude: Double,
    val longitude: Double,
    val distanceKm: Double,
)

private class EvStationListScreen(carContext: CarContext) : Screen(carContext) {
    // Mirrors GoCar's built-in Thailand EV dataset; can be backed by a shared
    // local SQLite/SharedPreferences cache populated by Flutter's PublicEvStationRepository.
    private val stations = listOf(
        NativeEvStation(
            name = "Tesla & EV Hub — centralwOrld",
            subtitle = "250 kW • CCS2, Type 2",
            latitude = 13.7466,
            longitude = 100.5393,
            distanceKm = 2.4,
        ),
        NativeEvStation(
            name = "PTT EV Station PluZ — วิภาวดีรังสิต",
            subtitle = "120 kW • CCS2, CHAdeMO, Type 2",
            latitude = 13.8161,
            longitude = 100.5612,
            distanceKm = 6.8,
        ),
        NativeEvStation(
            name = "PEA VOLTA — พระราม 9",
            subtitle = "120 kW • CCS2, Type 2",
            latitude = 13.7582,
            longitude = 100.5665,
            distanceKm = 7.1,
        ),
        NativeEvStation(
            name = "EleXA EGAT — บางนา-ตราด",
            subtitle = "125 kW • CCS2, Type 2",
            latitude = 13.6682,
            longitude = 100.6350,
            distanceKm = 14.5,
        ),
    )

    override fun onGetTemplate(): Template {
        val listBuilder = ItemList.Builder()

        stations.forEach { station ->
            val distanceText = SpannableString(" ").apply {
                setSpan(
                    DistanceSpan.create(
                        Distance.create(station.distanceKm, Distance.UNIT_KILOMETERS),
                    ),
                    0,
                    1,
                    Spanned.SPAN_INCLUSIVE_INCLUSIVE,
                )
            }

            val place = Place.Builder(
                CarLocation.create(station.latitude, station.longitude),
            ).setMarker(PlaceMarker.Builder().build()).build()

            val row = Row.Builder()
                .setTitle(station.name)
                .addText(distanceText)
                .addText(station.subtitle)
                .setBrowsable(true)
                .setMetadata(Metadata.Builder().setPlace(place).build())
                .setOnClickListener {
                    // Launches Android Auto's active turn-by-turn navigation directly to the charger.
                    val navIntent = Intent(
                        CarContext.ACTION_NAVIGATE,
                        Uri.parse("geo:${station.latitude},${station.longitude}?q=${Uri.encode(station.name)}"),
                    )
                    carContext.startCarApp(navIntent)
                }
                .build()

            listBuilder.addItem(row)
        }

        return PlaceListMapTemplate.Builder()
            .setTitle("GoCar จุดชาร์จ EV ใกล้เคียง")
            .setHeaderAction(Action.APP_ICON)
            .setCurrentLocationEnabled(true)
            .setItemList(listBuilder.build())
            .build()
    }
}
