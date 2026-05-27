import asyncio
import sys
from datetime import datetime
from sqlalchemy import select, delete
from sqlalchemy.orm import selectinload
from app.database import AsyncSessionLocal
from app.models.service import Service
from app.models.caregiver import Caregiver
from app.models.patient import Patient
from app.models.booking import Booking

# ANSI Escape Codes for stunning terminal visuals
CLR_CYAN = "\033[96m"
CLR_GREEN = "\033[92m"
CLR_YELLOW = "\033[93m"
CLR_RED = "\033[91m"
CLR_MAGENTA = "\033[95m"
CLR_BOLD = "\033[1m"
CLR_RESET = "\033[0m"


def print_header(title: str):
    print("\n" + f"{CLR_BOLD}{CLR_CYAN}=" * 65 + CLR_RESET)
    print(f" {CLR_BOLD}{CLR_MAGENTA}{title.center(63)}{CLR_RESET}")
    print(f"{CLR_BOLD}{CLR_CYAN}=" * 65 + CLR_RESET)


def format_time(dt: datetime) -> str:
    """Format datetime into a highly readable 12-hour local format."""
    return dt.strftime("%Y-%m-%d  %I:%M %p")


async def show_summary():
    print_header("FAMCARE SYSTEM DATA SUMMARY")
    try:
        async with AsyncSessionLocal() as session:
            # 1. Services
            res = await session.execute(select(Service).order_by(Service.name))
            services = res.scalars().all()
            print(f"\n{CLR_BOLD}{CLR_YELLOW}💼 Bookable Services ({len(services)} found):{CLR_RESET}")
            print("─" * 65)
            for s in services:
                print(f" {CLR_BOLD}{s.name:<25}{CLR_RESET} | Duration: {CLR_BOLD}{s.duration_minutes:>3}m{CLR_RESET} | Price: {CLR_GREEN}${s.price:<8}{CLR_RESET}")
                print(f"   {CLR_CYAN}ID:{CLR_RESET} {s.id}")
                print("─" * 65)

            # 2. Caregivers
            res = await session.execute(select(Caregiver).order_by(Caregiver.name))
            caregivers = res.scalars().all()
            print(f"\n{CLR_BOLD}{CLR_YELLOW}🧑‍⚕️ Active Caregivers ({len(caregivers)} found):{CLR_RESET}")
            print("─" * 65)
            for c in caregivers:
                print(f" • {CLR_BOLD}{c.name:<25}{CLR_RESET} | {CLR_CYAN}ID:{CLR_RESET} {c.id}")
            print("─" * 65)

            # 3. Patients
            res = await session.execute(select(Patient).order_by(Patient.name))
            patients = res.scalars().all()
            print(f"\n{CLR_BOLD}{CLR_YELLOW}👥 Registered Patients ({len(patients)} found):{CLR_RESET}")
            print("─" * 65)
            for p in patients:
                print(f" • {CLR_BOLD}{p.name:<25}{CLR_RESET} | {CLR_CYAN}Email:{CLR_RESET} {p.email:<25}")
            print("─" * 65)

    except Exception as e:
        print(f"\n{CLR_RED}❌ Error loading data: {e}{CLR_RESET}")


async def show_bookings():
    print_header("CURRENT BOOKINGS (HUMAN-READABLE)")
    try:
        async with AsyncSessionLocal() as session:
            # Fetch bookings with joined relationships loaded
            stmt = (
                select(Booking)
                .options(
                    selectinload(Booking.patient),
                    selectinload(Booking.caregiver),
                    selectinload(Booking.service),
                )
                .order_by(Booking.start_time)
            )
            res = await session.execute(stmt)
            bookings = res.scalars().all()

            if not bookings:
                print(f"\n {CLR_YELLOW}📭 No active bookings found in the database.{CLR_RESET}\n")
                return

            print(f"\n{CLR_BOLD}{CLR_GREEN}📅 Confirmed Appointments ({len(bookings)} found):{CLR_RESET}")
            print("═" * 65)

            for idx, b in enumerate(bookings, 1):
                patient_name = b.patient.name if b.patient else "Unknown"
                caregiver_name = b.caregiver.name if b.caregiver else "Unknown"
                service_name = b.service.name if b.service else "Unknown"
                duration = b.service.duration_minutes if b.service else 0
                price = b.service.price if b.service else 0.0

                print(f"{CLR_BOLD}{CLR_CYAN}[Appointment #{idx}]{CLR_RESET}")
                print(f" 👤 {CLR_BOLD}Patient:{CLR_RESET}    {patient_name}")
                print(f" 🧑‍⚕️ {CLR_BOLD}Caregiver:{CLR_RESET}  {caregiver_name}")
                print(f" 💼 {CLR_BOLD}Service:{CLR_RESET}    {service_name} ({duration} mins) — {CLR_GREEN}${price}{CLR_RESET}")
                print(f" 🕒 {CLR_BOLD}Schedule:{CLR_RESET}   {CLR_YELLOW}{format_time(b.start_time)}{CLR_RESET}  to  {CLR_YELLOW}{format_time(b.end_time)}{CLR_RESET}")
                print(f" 🔖 {CLR_BOLD}Status:{CLR_RESET}     {CLR_GREEN if b.status.value == 'confirmed' else CLR_RED}{b.status.value.upper()}{CLR_RESET}")
                print("─" * 65)
            print("═" * 65)

    except Exception as e:
        print(f"\n{CLR_RED}❌ Error loading bookings: {e}{CLR_RESET}")


async def clear_bookings():
    print_header("CLEANING SCHEDULES")
    confirm = input(f"\n{CLR_BOLD}{CLR_RED}⚠️ WARNING: Are you sure you want to delete ALL bookings? (y/N): {CLR_RESET}").strip().lower()
    if confirm != 'y':
        print(f"\n{CLR_GREEN}✅ Operation cancelled. Bookings are safe!{CLR_RESET}")
        return

    try:
        async with AsyncSessionLocal() as session:
            # Delete all bookings
            await session.execute(delete(Booking))
            await session.commit()
            print(f"\n{CLR_BOLD}{CLR_GREEN}✨ Success! All bookings have been permanently deleted.{CLR_RESET}")
            print(f"{CLR_CYAN}All caregivers and patient slots are now 100% open and available!{CLR_RESET}\n")
    except Exception as e:
        print(f"\n{CLR_RED}❌ Error clearing bookings: {e}{CLR_RESET}")


async def main_loop():
    while True:
        print("\n" + f"{CLR_BOLD}{CLR_CYAN}┌───────────────────────────────────────────────┐")
        print("│        FAMCARE DATABASE MANAGEMENT PANEL      │")
        print("├───────────────────────────────────────────────┤")
        print(f"│ {CLR_GREEN}1.{CLR_RESET}  📊 Show System Data Summary               │")
        print(f"│ {CLR_GREEN}2.{CLR_RESET}  📅 Show Bookings (Human-Readable)          │")
        print(f"│ {CLR_GREEN}3.{CLR_RESET}  🧹 Clear All Active Bookings (Reset)      │")
        print(f"│ {CLR_RED}4.{CLR_RESET}  🚪 Exit Control Panel                     │")
        print(f"└───────────────────────────────────────────────┘{CLR_RESET}")

        choice = input(f"{CLR_BOLD}Select an option (1-4): {CLR_RESET}").strip()

        if choice == '1':
            await show_summary()
        elif choice == '2':
            await show_bookings()
        elif choice == '3':
            await clear_bookings()
        elif choice == '4':
            print(f"\n{CLR_BOLD}{CLR_CYAN}👋 Goodbye! Have a fantastic coding session.{CLR_RESET}\n")
            break
        else:
            print(f"\n{CLR_RED}❌ Invalid choice. Please enter a number from 1 to 4.{CLR_RESET}")


if __name__ == "__main__":
    try:
        asyncio.run(main_loop())
    except KeyboardInterrupt:
        print(f"\n\n{CLR_BOLD}{CLR_CYAN}👋 Goodbye!{CLR_RESET}\n")
